package wordpresshx.cli.project;

import haxe.Timer;
import js.node.Fs;
import js.node.Path;
import js.node.fs.FSWatcher;
import js.node.fs.FSWatcher.FSWatcherEvent;
import js.node.fs.Stats;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.Sha256Digest;
import wordpresshx.cli.closedjson.JsonValue;

/** An effective input file as a read of the inputs saw it. */
private typedef ReadFile = {
	final sha256:String;
	final byteLength:Int;
}

private typedef WatchRule = {
	final path:String;
	final includes:Array<String>;
	final recursive:Bool;
}

/** Non-recursive portable subscriptions derived from the authenticated effective graph, with a file-time check for the events they lose. **/
class WatchGraph {
	/** The start of the event check directory's name; `PrivateTemporaryDirectory` adds the process ID. */
	public static inline final PROBE_PREFIX = "wordpresshx-watch-probe-";

	static inline final PROBE_FILE = "probe";
	static inline final PROBE_INTERVAL_MS = 20;
	// 10 s of writes while wphx dev is idle. Counted in writes, not in time: a build blocks the event loop, and the
	// reports queued behind it arrive after the next write.
	static inline final PROBE_WRITE_LIMIT = 500;

	/** How often the file-time check runs (`checkTimes`). */
	static inline final CHECK_INTERVAL_MS = 500;

	final root:String;
	final onChange:String->Void;
	final onProblem:String->Void;

	/** Called when the file-time check found a change that no read of the inputs has covered since (`checkTimes`). */
	final onUnseen:Void->Void;

	/**
		A failed event check leaves the input subscriptions in place. Warn and
		let the waiting callbacks recheck the inputs. Scheduling a repair as
		for a broken subscription can split the first burst of saves.
	**/
	final onUnconfirmed:String->Void;

	final watchers:Map<String, FSWatcher> = [];

	/**
		The paths that the file-time check compares, each with its `signature`
		at the last check or read; "" for a path not looked at yet.
	**/
	var checked:Map<String, String> = [];

	var checkTimer:Null<Timer> = null;

	/** Whether the last file-time check found a change that no read of the inputs (`inputsRead`) has covered since. */
	var unseenChange = false;

	/**
		The SHA-256 of each effective input file as the last read of the inputs
		saw it, when that read succeeded (`refresh` with `justRead`); empty
		from the start of a read until it has succeeded.
	**/
	var readDigests:Map<String, ReadFile> = [];

	final pollers:Map<String, Stats->Stats->Void> = [];
	var rules:Array<WatchRule> = [];
	var restartFiles:Array<String> = [];

	/** Files that a build reads and that are not effective inputs (`follow`), by their paths from the project root. */
	var followed:Array<String> = [];

	var ignored:Array<String> = [];
	var closed = false;

	/** The callbacks of `whenLive` that wait for the running event check. */
	var liveCallbacks:Array<Void->Void> = [];

	/** The private directory of the event checks, made by the first check; one numbered subdirectory per check. */
	var probeRoot:Null<String> = null;

	var probeSequence = 0;
	var probeWatcher:Null<FSWatcher> = null;
	var probeTimer:Null<Timer> = null;

	public function new(root:String, onChange:String->Void, onProblem:String->Void, onUnseen:Void->Void, onUnconfirmed:String->Void) {
		this.root = root;
		this.onChange = onChange;
		this.onProblem = onProblem;
		this.onUnseen = onUnseen;
		this.onUnconfirmed = onUnconfirmed;
	}

	/**
		Subscribe to the effective inputs of `context`; true when a subscription
		was made or closed, which `whenLive` must then confirm. `justRead` says
		that `context` comes from the read that just ended, so that its file
		digests are what that read saw (`alreadyRead`).
	**/
	public function refresh(context:ProjectContext, justRead:Bool):Bool {
		if (closed) {
			return false;
		}
		if (justRead) {
			final digests:Map<String, ReadFile> = [];
			for (value in ProjectContract.array(context.effectiveInputs, "files", "effective inputs")) {
				digests.set(Path.resolve(root, ProjectContract.string(value, "path", "effective input file")), {
					sha256: ProjectContract.string(value, "sha256", "effective input file"),
					byteLength: ProjectContract.integer(value, "byteLength", "effective input file")
				});
			}
			readDigests = digests;
		}
		rules = readRules(context.effectiveInputs);
		restartFiles = readRestartFiles(context.effectiveInputs);
		ignored = strings(context.effectiveInputs, "ignoredRoots", "effective inputs");
		ignored.sort(ProjectJson.compareText);
		final desired = desiredSubscriptions();
		final removals:Array<String> = [];
		for (absolute => _ in watchers) {
			if (!desired.exists(absolute)) {
				removals.push(absolute);
			}
		}
		removals.sort(ProjectJson.compareText);
		for (absolute in removals) {
			final watcher = watchers.get(absolute);
			if (watcher != null) {
				watcher.close();
			}
			watchers.remove(absolute);
		}

		final additions:Array<String> = [];
		for (absolute => _ in desired) {
			if (!watchers.exists(absolute)) {
				additions.push(absolute);
			}
		}
		additions.sort(ProjectJson.compareText);
		for (absolute in additions) {
			addWatcher(absolute);
		}
		refreshPollers();
		refreshChecked(context, desired);
		return additions.length > 0 || removals.length > 0;
	}

	/**
		From the next `refresh` on, also report each change of `paths`: the
		`externPhp` files, which may lie outside the project, and which are
		known only once the plugin's plan is.
	**/
	public function follow(paths:Array<String>):Void {
		followed = paths.copy();
	}

	/**
		A read of the effective inputs starts now: it covers every change made
		so far, so the file-time check compares with the files as they are now.
		Call it just before each read, never after: a save made between the
		read and this call would then be in neither.
	**/
	public function inputsRead():Void {
		unseenChange = false;
		readDigests = [];
		for (absolute in [for (path in checked.keys()) path]) {
			checked.set(absolute, signature(absolute));
		}
	}

	/**
		Whether an event about the effective input file `absolute` is old news:
		its bytes are those that the last successful read saw. A late event of
		fseventsd for a save that the file-time check already had built would
		otherwise report that save a second time. The bytes decide, not the
		file times, which can be as coarse as a second or two on some file
		systems (HFS+, FAT, network mounts); a file of another size is new
		without being read.
	**/
	function alreadyRead(absolute:String):Bool {
		final known = readDigests.get(absolute);
		if (known == null) {
			return false;
		}
		return try Fs.statSync(absolute).size == known.byteLength
			&& Sha256Digest.ofBytes(Fs.readFileSync(absolute)) == known.sha256 catch (_:haxe.Exception) false;
	}

	/** The next check, CHECK_INTERVAL_MS after this one ends, so that a slow check on a large project is not run back to back. */
	function scheduleCheck():Void {
		checkTimer = Timer.delay(() -> {
			checkTimes();
			if (!closed) {
				scheduleCheck();
			}
		}, CHECK_INTERVAL_MS);
	}

	/**
		The safety net for the saves that `fs.watch` does not report: every
		CHECK_INTERVAL_MS, compare the size, times and inode of each effective
		input file and each subscribed directory (whose times change when an
		entry is added, removed or renamed) with the last check. On macOS, Node
		gets file events from fseventsd, which serves every process of the
		machine. On a Mac at load average 30 to 40, with fseventsd at 80 % CPU,
		single writes into a directory watched for minutes were reported 1.6 to
		19.5 s late, or not within 60 s, and libuv discards the notice that
		events were dropped. Without this check such a save was built late, or
		only after the next save.

		A change that the check finds is reported (`onUnseen`) at the next
		check, unless a read of the inputs (`inputsRead`) came in between, as
		one does for each change that `fs.watch` reports: so the check does not
		race a watcher that works, and finds each lost save within about two
		intervals. `wphx dev` then reads the inputs and builds them only when
		they differ from the inputs of the last build.
	**/
	function checkTimes():Void {
		if (closed) {
			return;
		}
		if (unseenChange) {
			unseenChange = false;
			// May read the inputs (inputsRead), which then also covers the changes compared below.
			onUnseen();
			if (closed) {
				return;
			}
		}
		for (absolute in [for (path in checked.keys()) path]) {
			final current = signature(absolute);
			if (current != checked.get(absolute)) {
				checked.set(absolute, current);
				unseenChange = true;
			}
		}
	}

	/**
		Check the effective input files of `context` and the subscribed paths;
		a path new to the check counts as changed once. The check's timer runs
		until `close` and holds the process, which the subscriptions do not.
	**/
	function refreshChecked(context:ProjectContext, desired:Map<String, Bool>):Void {
		final paths:Array<String> = [for (absolute in desired.keys()) absolute];
		for (value in ProjectContract.array(context.effectiveInputs, "files", "effective inputs")) {
			paths.push(Path.resolve(root, ProjectContract.string(value, "path", "effective input file")));
		}
		// No input, but wphx dev builds again after npm installed packages (DevEngine.reinstalled).
		paths.push(Path.resolve(root, ProjectPackages.INSTALL_RECORD));
		final next:Map<String, String> = [];
		for (absolute in paths) {
			final known = checked.get(absolute);
			next.set(absolute, known == null ? "" : known);
		}
		checked = next;
		if (checkTimer == null) {
			scheduleCheck();
		}
	}

	/** What the file-time check compares: size, modification and change time, and inode; "missing" when the path cannot be read. */
	static function signature(absolute:String):String {
		return try {final stats = Fs.statSync(absolute);
			stats.size
			+ ":"
			+ stats.mtime.getTime()
			+ ":"
			+ stats.ctime.getTime()
			+ ":"
			+ stats.ino;
		} catch (_:haxe.Exception) {
			"missing";
		}
	}

	/**
		Call `callback` once the subscriptions report events.

		On macOS, Node watches every directory through one FSEvents stream per
		process. Each new subscription makes libuv stop that stream and start a
		new one on another thread, after `fs.watch` has returned (closing a
		subscription restarts it too, but before `close` returns). Until the
		new stream runs, no subscription reports anything, and a change made in
		that time raises no event at all. The gap is usually a few milliseconds
		(up to about 70 ms measured on a loaded Mac), but under heavy load a
		save made about a second after the subscriptions was lost, and nothing
		reports the gap's end.

		So the check subscribes, after every other subscription, to a new
		directory of its own outside the project, and writes a file there until
		that subscription reports it. Only a stream started after every
		subscription was made watches that new directory, so from then on every
		change is reported. A new call restarts the check, and its callback
		waits with the earlier ones. On Linux and Windows, a subscription
		reports events as soon as `fs.watch` returns, and the first write
		confirms it.

		When the check cannot run, or sees nothing after 500 writes (10 s while
		wphx dev is idle), `callback` runs anyway and the problem is reported.
	**/
	public function whenLive(callback:Void->Void):Void {
		if (closed) {
			return;
		}
		liveCallbacks.push(callback);
		startProbe(true);
	}

	function startProbe(retry:Bool):Void {
		stopProbe(true);
		probeSequence++;
		final sequence = probeSequence;
		var file = "";
		try {
			final parent = probeRoot == null ? PrivateTemporaryDirectory.create(PROBE_PREFIX) : probeRoot;
			probeRoot = parent;
			// Inside the project, a stream from before the latest subscription also watches the check's directory.
			if (!StringTools.startsWith(Fs.realpathSync(parent) + Path.sep, Fs.realpathSync(root) + Path.sep)) {
				final directory = Path.join(parent, Std.string(sequence));
				Fs.mkdirSync(directory);
				final watcher = Fs.watch(directory, {persistent: false, recursive: false}, (_, _) -> {
					if (sequence == probeSequence && probeTimer != null) {
						live();
					}
				});
				watcher.on(FSWatcherEvent.Error, error -> {
					if (sequence == probeSequence && probeTimer != null) {
						unconfirmed(error.message);
					}
				});
				probeWatcher = watcher;
				file = Path.join(directory, PROBE_FILE);
			}
		} catch (_:haxe.Exception) {
			// A cleaner of temporary files may have removed the check's directory: make a new one, once.
			stopProbe(true);
			removeProbeRoot();
			if (retry) {
				startProbe(false);
			} else {
				unconfirmed("a temporary directory could not be made or watched");
			}
			return;
		}
		if (file == "") {
			unconfirmed("the temporary directory is inside the project");
			return;
		}
		var writes = 0;
		final write = () -> {
			writes++;
			try {
				Fs.writeFileSync(file, Std.string(writes));
			} catch (_:haxe.Exception) {
				unconfirmed("its file could not be written");
			}
		};
		final timer = new Timer(PROBE_INTERVAL_MS);
		probeTimer = timer;
		timer.run = () -> {
			if (writes < PROBE_WRITE_LIMIT) {
				write();
				return;
			}
			unconfirmed("no file event arrived within 10 s");
		};
		write();
	}

	/** Run the waiting callbacks without a confirmed event, and say so. */
	function unconfirmed(reason:String):Void {
		onUnconfirmed("wphx dev could not confirm that its new watch subscriptions report file events ("
			+ reason
			+ "); until they do, it finds a save only by its file-time check, about a second later");
		live();
	}

	/** The check is over: run the waiting callbacks. The check's subscription stays until the next check, since closing it would restart the stream. */
	function live():Void {
		stopProbe(false);
		final callbacks = liveCallbacks;
		liveCallbacks = [];
		for (callback in callbacks) {
			callback();
		}
	}

	function removeProbeRoot():Void {
		final parent = probeRoot;
		if (parent != null) {
			try {
				Fs.rmdirSync(parent);
			} catch (_:haxe.Exception) {}
			probeRoot = null;
		}
	}

	function stopProbe(closeSubscription:Bool):Void {
		final timer = probeTimer;
		if (timer != null) {
			timer.stop();
			probeTimer = null;
		}
		if (!closeSubscription) {
			return;
		}
		final watcher = probeWatcher;
		if (watcher != null) {
			watcher.close();
			probeWatcher = null;
		}
		removeProbeDirectory();
	}

	/** Remove the directory of the latest event check and its file. */
	function removeProbeDirectory():Void {
		final parent = probeRoot;
		if (parent == null) {
			return;
		}
		final directory = Path.join(parent, Std.string(probeSequence));
		try {
			final file = Path.join(directory, PROBE_FILE);
			if (Fs.existsSync(file)) {
				Fs.unlinkSync(file);
			}
			if (Fs.existsSync(directory)) {
				Fs.rmdirSync(directory);
			}
		} catch (_:haxe.Exception) {}
	}

	/**
		Stop reporting, for the shutdown of wphx dev. Outside Windows the
		directory subscriptions stay open, muted (`closed`), until the process
		exits. On macOS each `close` blocks the event loop until libuv has
		restarted its FSEvents stream through fseventsd, which took 0.1 to
		2.9 s for each of the 17 subscriptions of a new plugin on a loaded Mac,
		so closing them one by one delayed the exit by many seconds, before the
		compile server and the services were stopped. The subscriptions do not
		hold the process (`persistent: false`), and DevEngine.shutdown exits
		without Node's own closing of them at exit, which costs the same. On
		Windows closing is cheap, and the check's directory can only be
		removed once its subscription is closed.
	**/
	public function close():Void {
		if (closed) {
			return;
		}
		closed = true;
		liveCallbacks = [];
		final timer = checkTimer;
		if (timer != null) {
			timer.stop();
			checkTimer = null;
		}
		checked.clear();
		readDigests.clear();
		final keepOpen = NodeGlobals.process().platform != "win32";
		stopProbe(!keepOpen);
		if (keepOpen) {
			removeProbeDirectory();
		}
		removeProbeRoot();
		if (!keepOpen) {
			final paths = [for (absolute in watchers.keys()) absolute];
			paths.sort(ProjectJson.compareText);
			for (absolute in paths) {
				final watcher = watchers.get(absolute);
				if (watcher != null) {
					watcher.close();
				}
			}
			watchers.clear();
		}
		final polledPaths = [for (absolute in pollers.keys()) absolute];
		polledPaths.sort(ProjectJson.compareText);
		for (absolute in polledPaths) {
			final listener = pollers.get(absolute);
			if (listener != null) {
				Fs.unwatchFile(absolute, listener);
			}
		}
		pollers.clear();
	}

	function refreshPollers():Void {
		final desired:Map<String, String> = [];
		for (relative in restartFiles) {
			final absolute = Path.resolve(root, relative);
			try {
				final stats = Fs.lstatSync(absolute);
				if (!stats.isSymbolicLink() && stats.isFile()) {
					desired.set(absolute, relative);
				}
			} catch (_:haxe.Exception) {}
		}
		for (relative in followed) {
			// Also when it is missing: the build that failed for that reason is repeated once the file is back.
			desired.set(Path.resolve(root, relative), relative);
		}
		final removals:Array<String> = [];
		for (absolute => _ in pollers) {
			if (!desired.exists(absolute)) {
				removals.push(absolute);
			}
		}
		for (absolute in removals) {
			final listener = pollers.get(absolute);
			if (listener != null) {
				Fs.unwatchFile(absolute, listener);
			}
			pollers.remove(absolute);
		}
		for (absolute => relative in desired) {
			if (pollers.exists(absolute)) {
				continue;
			}
			final listener = (current:Stats, previous:Stats) -> {
				final contentIdentityChanged = current.size != previous.size
					|| current.mtime.getTime() != previous.mtime.getTime()
					|| current.ctime.getTime() != previous.ctime.getTime()
					|| current.ino != previous.ino;
				if (!closed && contentIdentityChanged && (followed.indexOf(relative) != -1 || !isIgnored(relative))) {
					onChange(relative);
				}
			};
			Fs.watchFile(absolute, {persistent: true, interval: 200}, listener);
			pollers.set(absolute, listener);
		}
	}

	function addWatcher(absolute:String):Void {
		try {
			final stats = Fs.lstatSync(absolute);
			if (stats.isSymbolicLink() || (!stats.isDirectory() && !stats.isFile())) {
				return;
			}
			final exactFile = stats.isFile() ? Path.relative(root, absolute).split("\\").join("/") : null;
			// Not persistent: the file-time check's timer holds the process while wphx dev runs, and the shutdown does not
			// wait for the subscriptions (close).
			final watcher = Fs.watch(absolute, {persistent: false, recursive: false}, (event, filename) -> {
				if (closed) {
					return;
				}
				final candidate = exactFile == null ? changedPath(absolute, filename) : exactFile;
				final named = exactFile != null ? absolute : (filename == null
					|| filename.length == 0 ? null : Path.resolve(absolute, filename));
				if (candidate != null && isRelevant(candidate) && (named == null || !alreadyRead(named))) {
					onChange(candidate);
				}
			});
			watcher.on(FSWatcherEvent.Error, error -> {
				if (closed) {
					// Shutting down: the subscription is left to the process's exit (close).
					return;
				}
				watcher.close();
				watchers.remove(absolute);
				onProblem(error.message);
			});
			watchers.set(absolute, watcher);
		} catch (failure:haxe.Exception) {
			onProblem("could not subscribe to an effective-input directory");
		}
	}

	function changedPath(directory:String, filename:String):Null<String> {
		if (filename == null || filename.length == 0) {
			return "wordpress-hx.json";
		}
		final absolute = Path.resolve(directory, filename);
		var relative = Path.relative(root, absolute).split("\\").join("/");
		if (relative.length == 0 || relative == "." || StringTools.startsWith(relative, "../") || relative == "..") {
			return "wordpress-hx.json";
		}
		try {
			return ProjectContract.relativePath(relative, "watch event path");
		} catch (_:haxe.Exception) {
			return null;
		}
	}

	function isRelevant(candidate:String):Bool {
		if (isIgnored(candidate)) {
			return false;
		}
		if (restartFiles.indexOf(candidate) != -1) {
			return true;
		}
		for (rule in rules) {
			if (rule.recursive) {
				if (rule.path == "."
					|| candidate == rule.path
					|| ProjectContract.nested(rule.path, candidate)
					|| ProjectContract.nested(candidate, rule.path)) {
					return true;
				}
				continue;
			}
			for (include in rule.includes) {
				final exact = rule.path == "." ? include : rule.path + "/" + include;
				if (candidate == exact || ProjectContract.nested(candidate, exact)) {
					return true;
				}
			}
		}
		return false;
	}

	function desiredSubscriptions():Map<String, Bool> {
		final result:Map<String, Bool> = [];
		for (relative in restartFiles) {
			addExistingFile(relative, result);
			addNearestDirectory(Path.dirname(relative).split("\\").join("/"), result);
		}
		for (rule in rules) {
			if (rule.recursive) {
				collectDirectories(rule.path, result);
			} else {
				addNearestDirectory(rule.path, result);
				for (include in rule.includes) {
					final parent = Path.dirname(include).split("\\").join("/");
					final exact = rule.path == "." ? include : rule.path + "/" + include;
					addExistingFile(exact, result);
					if (parent != ".") {
						addNearestDirectory(rule.path == "." ? parent : rule.path + "/" + parent, result);
					}
				}
			}
		}
		return result;
	}

	function addExistingFile(relative:String, result:Map<String, Bool>):Void {
		final absolute = Path.resolve(root, relative);
		try {
			final stats = Fs.lstatSync(absolute);
			if (!stats.isSymbolicLink() && stats.isFile()) {
				result.set(absolute, true);
			}
		} catch (_:haxe.Exception) {}
	}

	function collectDirectories(relative:String, result:Map<String, Bool>):Void {
		if (relative != "." && isIgnored(relative)) {
			return;
		}
		final absolute = relative == "." ? root : Path.resolve(root, relative);
		if (!Fs.existsSync(absolute)) {
			addNearestDirectory(relative, result);
			return;
		}
		final stats = Fs.lstatSync(absolute);
		if (stats.isSymbolicLink() || !stats.isDirectory()) {
			addNearestDirectory(Path.dirname(relative).split("\\").join("/"), result);
			return;
		}
		result.set(absolute, true);
		final names = Fs.readdirSync(absolute);
		names.sort(ProjectJson.compareText);
		for (name in names) {
			final childRelative = relative == "." ? name : relative + "/" + name;
			if (isIgnored(childRelative)) {
				continue;
			}
			final childAbsolute = Path.resolve(root, childRelative);
			try {
				final childStats = Fs.lstatSync(childAbsolute);
				if (!childStats.isSymbolicLink() && childStats.isDirectory()) {
					collectDirectories(childRelative, result);
				}
			} catch (_:haxe.Exception) {}
		}
	}

	function addNearestDirectory(relative:String, result:Map<String, Bool>):Void {
		var candidate = relative == "." ? root : Path.resolve(root, relative);
		while (candidate != root && !Fs.existsSync(candidate)) {
			candidate = Path.dirname(candidate);
		}
		if (!StringTools.startsWith(candidate + Path.sep, root + Path.sep) && candidate != root) {
			return;
		}
		try {
			final stats = Fs.lstatSync(candidate);
			if (!stats.isSymbolicLink() && stats.isDirectory()) {
				result.set(candidate, true);
			}
		} catch (_:haxe.Exception) {}
	}

	function isIgnored(relative:String):Bool {
		for (candidate in ignored) {
			if (relative == candidate || ProjectContract.nested(candidate, relative)) {
				return true;
			}
		}
		return false;
	}

	static function readRules(effectiveInputs:JsonValue):Array<WatchRule> {
		final result:Array<WatchRule> = [];
		for (value in ProjectContract.array(effectiveInputs, "discoveryRoots", "effective inputs")) {
			final path = ProjectContract.string(value, "path", "discovery root");
			final includes = strings(value, "includes", "discovery root");
			var recursive = false;
			for (include in includes) {
				if (StringTools.startsWith(include, "**/")) {
					recursive = true;
				}
			}
			result.push({path: path, includes: includes, recursive: recursive});
		}
		result.sort((left, right) -> ProjectJson.compareText(left.path, right.path));
		return result;
	}

	static function readRestartFiles(effectiveInputs:JsonValue):Array<String> {
		final compileServer = ProjectContract.fieldObject(effectiveInputs, "compileServer", "effective inputs");
		final roles = strings(compileServer, "restartFileRoles", "effective inputs.compileServer");
		final result:Array<String> = [];
		for (value in ProjectContract.array(effectiveInputs, "files", "effective inputs")) {
			final role = ProjectContract.string(value, "role", "effective input file");
			if (roles.indexOf(role) != -1) {
				result.push(ProjectContract.string(value, "path", "effective input file"));
			}
		}
		result.sort(ProjectJson.compareText);
		return result;
	}

	static function strings(value:JsonValue, name:String, label:String):Array<String> {
		return ProjectContract.sortedUniqueStrings(ProjectContract.array(value, name, label), label + "." + name, (item, _) -> item);
	}
}
