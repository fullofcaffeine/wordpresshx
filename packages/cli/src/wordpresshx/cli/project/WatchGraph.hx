package wordpresshx.cli.project;

import haxe.Timer;
import js.node.Fs;
import js.node.Path;
import js.node.fs.FSWatcher;
import js.node.fs.FSWatcher.FSWatcherEvent;
import js.node.fs.Stats;
import wordpresshx.cli.closedjson.JsonValue;

private typedef WatchRule = {
	final path:String;
	final includes:Array<String>;
	final recursive:Bool;
}

/** Non-recursive portable subscriptions derived from the authenticated effective graph. **/
class WatchGraph {
	/** The start of the event check directory's name; `PrivateTemporaryDirectory` adds the process ID. */
	public static inline final PROBE_PREFIX = "wordpresshx-watch-probe-";

	static inline final PROBE_FILE = "probe";
	static inline final PROBE_INTERVAL_MS = 20;
	// 10 s of writes while wphx dev is idle. Counted in writes, not in time: a build blocks the event loop, and the
	// reports queued behind it arrive after the next write.
	static inline final PROBE_WRITE_LIMIT = 500;

	final root:String;
	final onChange:String->Void;
	final onProblem:String->Void;
	final watchers:Map<String, FSWatcher> = [];
	final pollers:Map<String, Stats->Stats->Void> = [];
	var rules:Array<WatchRule> = [];
	var restartFiles:Array<String> = [];
	var ignored:Array<String> = [];
	var closed = false;

	/** The callbacks of `whenLive` that wait for the running event check. */
	var liveCallbacks:Array<Void->Void> = [];

	/** The private directory of the event checks, made by the first check; one numbered subdirectory per check. */
	var probeRoot:Null<String> = null;

	var probeSequence = 0;
	var probeWatcher:Null<FSWatcher> = null;
	var probeTimer:Null<Timer> = null;

	public function new(root:String, onChange:String->Void, onProblem:String->Void) {
		this.root = root;
		this.onChange = onChange;
		this.onProblem = onProblem;
	}

	/** Subscribe to the effective inputs of `context`; true when a subscription was made or closed, which `whenLive` must then confirm. */
	public function refresh(context:ProjectContext):Bool {
		if (closed) {
			return false;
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
		return additions.length > 0 || removals.length > 0;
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
		onProblem("wphx dev could not confirm that its new watch subscriptions report file events ("
			+ reason
			+ "); a save made in the next moments may go unnoticed");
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

	public function close():Void {
		if (closed) {
			return;
		}
		closed = true;
		liveCallbacks = [];
		stopProbe(true);
		removeProbeRoot();
		final paths = [for (absolute in watchers.keys()) absolute];
		paths.sort(ProjectJson.compareText);
		for (absolute in paths) {
			final watcher = watchers.get(absolute);
			if (watcher != null) {
				watcher.close();
			}
		}
		watchers.clear();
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
				if (!closed && contentIdentityChanged && !isIgnored(relative)) {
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
			final watcher = Fs.watch(absolute, {persistent: true, recursive: false}, (event, filename) -> {
				if (closed) {
					return;
				}
				final candidate = exactFile == null ? changedPath(absolute, filename) : exactFile;
				if (candidate != null && isRelevant(candidate)) {
					onChange(candidate);
				}
			});
			watcher.on(FSWatcherEvent.Error, error -> {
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
