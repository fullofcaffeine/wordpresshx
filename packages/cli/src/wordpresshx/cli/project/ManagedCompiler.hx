package wordpresshx.cli.project;

import haxe.Timer;
import js.node.Buffer;
import js.node.ChildProcess;
import js.node.Fs;
import js.node.Net;
import js.node.Path;
import js.node.child_process.ChildProcess as SpawnedProcess;
import js.node.child_process.ChildProcess.ChildProcessEvent;
import js.node.net.Server.ServerEvent;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;

/** Disposable project-local Haxe wait server with an exact compatibility lease. **/
class ManagedCompiler {
	static inline final START_TIMEOUT_MS = 3000;
	static inline final STOP_TIMEOUT_MS = 1500;
	static inline final STARTUP_PROBE_TIMEOUT_MS = 1000;
	static inline final POST_FAILURE_PROBE_TIMEOUT_MS = 10000;

	final warning:String->Void;

	/** An information line: something works, but more slowly than it could. */
	final note:String->Void;

	/** A warning that the server returned a result a direct compile contradicts (`serverWrong`). */
	final wrong:String->Void;

	var child:Null<SpawnedProcess>;
	var port:Null<Int>;

	/** The fixed paths of the server's requests; it lives as long as the server (CompileServerSession). */
	var session:Null<CompileServerSession>;

	/** The executable for the requests of the server being started: see `resolveClient`. */
	var client = "haxe";

	/** Whether `haxe` on PATH, which starts the server, is the Lix shim: see `resolveClient`. */
	var lixServer = false;

	/** Whether the last typing compile of this session wrote a plugin plan. */
	var planned = false;

	/** Whether this session reported why its requests cannot use the Lix shim's binary: once per session. */
	var clientReported = false;

	var compatibilityDigest:Null<String>;
	var fallbackDigest:Null<String>;
	var cookiePath:Null<String>;
	var cookieBytes:Null<Buffer>;
	var runtimePath:Null<String>;
	var runtimeCreated = false;
	var ready = false;
	var stopping = false;
	var childExited = false;

	/** Servers being stopped (`terminate`), the current one or dropped ones. */
	final terminating:Array<SpawnedProcess> = [];

	/** What `shutdown` runs once no server is being stopped any more. */
	var stoppedCallbacks:Array<Void->Void> = [];

	var closed = false;

	public function new(warning:String->Void, note:String->Void, wrong:String->Void) {
		this.warning = warning;
		this.note = note;
		this.wrong = wrong;
	}

	/** Callback arguments are cache available and newly started. **/
	public function ensure(context:ProjectContext, callback:Bool->Bool->Void):Void {
		final digest = serverDigest(context);
		if (closed) {
			callback(false, false);
			return;
		}
		if (ready && compatibilityDigest == digest && child != null && port != null) {
			callback(true, false);
			return;
		}
		if (fallbackDigest == digest) {
			callback(false, false);
			return;
		}
		final begin = () -> start(context, digest, callback);
		if (child != null) {
			stopOwned(begin);
		} else {
			begin();
		}
	}

	public function typeProject(context:ProjectContext):Array<CliFailure> {
		final current = session;
		if (!ready || child == null || current == null || compatibilityDigest != serverDigest(context)) {
			return typeDirectly(context);
		}
		if (!current.intact()) {
			// Someone removed or replaced the private directory. The settings check and the private PHP compile
			// run in its `work` folders, so the server's working directory may be gone with it, and a Haxe 4.3.7
			// server whose working directory is gone answers every later request with status 0 and no output.
			// A new directory cannot repair that: drop the server; the next build starts a new one.
			warning("the compile server's private directory was removed or changed; this build compiles directly and the next build starts a new compile server");
			abandon();
			return typeDirectly(context);
		}
		var warnings:Array<CliFailure>;
		try {
			warnings = CompilerRunner.compile(context, current);
		} catch (failure:CompileInterrupted) {
			// A signal ended the request, not the server: neither a probe nor a direct compile, which could take as
			// long as the build that was stopped.
			throw failure;
		} catch (failure:haxe.Exception) {
			// Most failures are the project's own errors, also from the markup or editor compile. The
			// probe can go through the Lix shim, which can take a second on a busy machine, so a short
			// timeout would abandon a working server and its cache.
			if (CompilerRunner.probeServer(context, current.haxe, current.port, POST_FAILURE_PROBE_TIMEOUT_MS)) {
				throw failure;
			}
			warning("the owned Haxe cache stopped responding; this build is using direct compilation");
			abandon();
			return typeDirectly(context);
		}
		final root = context.bootstrap.root;
		if (PluginCompilationRegistry.get(root) == null && (planned || livePlugin(context))) {
			// No plan means "no plugin", but a server request can also end with status 0 without compiling
			// (see above). The direct compile decides; publishing a project without its plugin would remove it.
			final direct = typeDirectly(context);
			if (PluginCompilationRegistry.get(root) != null) {
				serverWrong("the compile server answered the typing compile without a plugin plan, but a direct compile of the same source wrote one; this build compiles directly and the next build starts a new compile server");
				return direct;
			}
			// The direct compile agrees, but the server's answer never showed that it compiled at all: a server that
			// answers without compiling would publish a later type error as a success. Drop it, at the cost of one
			// new server when a plugin was really removed.
			warning("the compile server answered the typing compile without a plugin plan, as a direct compile of the same source does, but that answer does not show that it compiled; the next build starts a new compile server");
			abandon();
			return direct;
		}
		planned = PluginCompilationRegistry.get(root) != null;
		return warnings;
	}

	/**
		Drop the server after it returned a result that a direct compile of
		the same source contradicts; the next build starts a new one. The
		session says so once for each time, with `WPHX2104`.
	**/
	public function serverWrong(message:String):Void {
		wrong(message);
		abandon();
	}

	/** The typing compile without the server, which also records whether it wrote a plan. */
	public function typeDirectly(context:ProjectContext, ?onTyped:Void->Void):Array<CliFailure> {
		final warnings = CompilerRunner.compile(context, null, onTyped);
		planned = PluginCompilationRegistry.get(context.bootstrap.root) != null;
		return warnings;
	}

	/** Whether the generation that `wphx dev` last published has a plugin: an output root holds its plan. */
	static function livePlugin(context:ProjectContext):Bool {
		for (root in context.bootstrap.outputRoots) {
			if (Fs.existsSync(Path.join(context.bootstrap.root, root.path, ".wphx/plugin-plan.json"))) {
				return true;
			}
		}
		return false;
	}

	/** Stop the server, and wait for the servers that were dropped earlier and are still being stopped. */
	public function shutdown(callback:Void->Void):Void {
		closed = true;
		stopOwned(() -> {
			if (terminating.length == 0) {
				callback();
			} else {
				stoppedCallbacks.push(callback);
			}
		});
	}

	/**
		Stop the server at once, for an exit that does not wait (a second
		Ctrl-C): SIGKILL to its process group, then its lease and private
		directory are removed.
	**/
	public function forceStop():Void {
		closed = true;
		final current = child;
		if (current != null) {
			signalServer(current, "SIGKILL");
		}
		for (server in terminating) {
			signalServer(server, "SIGKILL");
		}
		cleanupLease();
		clearServer();
	}

	public inline function ownsServer():Bool {
		return child != null;
	}

	function start(context:ProjectContext, digest:String, callback:Bool->Bool->Void):Void {
		if (!claimLease(context)) {
			fallbackDigest = digest;
			callback(false, false);
			return;
		}
		resolveClient(context);
		reservePort(selected -> {
			if (selected == null || closed) {
				fallback(context, digest, callback, "could not reserve an isolated loopback port for the Haxe cache");
				return;
			}
			spawnServer(context, selected, digest, callback);
		});
	}

	function spawnServer(context:ProjectContext, selected:Int, digest:String, callback:Bool->Bool->Void):Void {
		var spawned:SpawnedProcess;
		try {
			spawned = spawnWaiting(context, selected);
		} catch (_:haxe.Exception) {
			fallback(context, digest, callback, "could not start the exact project Haxe cache");
			return;
		}
		final serverPid:Null<Int> = spawned.pid;
		if (serverPid == null) {
			// Node reports this failure with an error event too, which needs a listener.
			spawned.once(ChildProcessEvent.Error, _ -> {});
			fallback(context, digest, callback, "could not start the exact project Haxe cache");
			return;
		}
		child = spawned;
		port = selected;
		compatibilityDigest = digest;
		childExited = false;
		// The flag is the current server's: a dropped server can exit after the next one has started.
		spawned.once(ChildProcessEvent.Error, _ -> if (child == spawned) childExited = true);
		spawned.once(ChildProcessEvent.Exit, (_:Int, _:String) -> {
			if (child != spawned) {
				return;
			}
			childExited = true;
			if (ready && !stopping) {
				warning("the owned Haxe cache exited; the next rebuild will start a replacement or compile directly");
				// The real Haxe server of a Lix shim that exited may still run.
				signalServer(spawned, "SIGKILL");
				cleanupLease();
				removeSession();
				child = null;
				port = null;
				compatibilityDigest = null;
				ready = false;
			}
		});

		// After the listeners: a failure stops the server, which may then report an error.
		try {
			// At once: a wphx dev killed while the server starts leaves it to the next start (claimLease).
			writeLease(context, selected, digest, serverPid);
		} catch (_:haxe.Exception) {
			fallback(context, digest, callback, "could not authenticate the project-local Haxe cache lease");
			return;
		}

		final startedAt = Date.now().getTime();
		var probe:Void->Void = null;
		probe = () -> {
			if (closed || child != spawned || childExited) {
				fallback(context, digest, callback, "the project Haxe cache exited before readiness");
				return;
			}
			final version = CompilerRunner.serverVersion(context, client, selected, STARTUP_PROBE_TIMEOUT_MS);
			if (version != null) {
				// The server compiles; a server compile needs no per-build version check (PluginPrivateRuntimeCompiler).
				final expected = try LixHaxeBinary.lockedVersion(context) catch (_:haxe.Exception) "";
				if (version != expected) {
					fallback(context, digest, callback, "the project Haxe cache runs Haxe "
						+ version
						+ ", not the Haxe "
						+ expected
						+ " of the project lock");
					return;
				}
				try {
					final requests = new RequestServers(context, client, warning, wrong, () -> updateLease());
					session = CompileServerSession.create(selected, client, lixServer, requests);
				} catch (_:haxe.Exception) {
					fallback(context, digest, callback, "could not create the private directory of the project Haxe cache");
					return;
				}
				ready = true;
				fallbackDigest = null;
				callback(true, true);
				return;
			}
			if (Date.now().getTime() - startedAt >= START_TIMEOUT_MS) {
				// serverVersion is null both when nothing answers and when the reply is no version.
				fallback(context, digest, callback, "the project Haxe cache was not reachable within the bounded startup window");
				return;
			}
			Timer.delay(probe, 40);
		};
		Timer.delay(probe, 20);
	}

	/** Start `haxe --wait` for the project on `port`. */
	public static function spawnWaiting(context:ProjectContext, port:Int):SpawnedProcess {
		return ChildProcess.spawn("haxe", ["--wait", Std.string(port)], {
			cwd: context.bootstrap.root,
			// Outside Windows the server leads a process group of its own (signalServer), and a terminal's
			// Ctrl-C reaches only wphx dev and its build, which then stops the server.
			detached: NodeGlobals.process().platform != "win32",
			stdio: "ignore"
		});
	}

	/**
		Find the executable for the requests of the server being started:
		the Haxe binary that the Lix shim on PATH runs (LixHaxeBinary), else
		`haxe` from PATH. When the shim's binary cannot be used, the session
		says why once: a warning when it is missing or reports another version,
		an information line when `haxe` is a script that starts the shim (pnpm,
		Windows). It is found again for each server, and a change of
		`.haxerc` restarts the server (its role is a restart file of the
		compile server), so a new version is found too. It also records
		whether the server starts behind the Lix shim, which the editor
		compiles need (PluginEditorBuild).
	**/
	function resolveClient(context:ProjectContext):Void {
		final found = LixHaxeBinary.find(context);
		lixServer = switch found {
			case NotShim: false;
			case Found(_) | Wrapped(_) | NotFound(_): true;
		};
		switch found {
			case Found(path):
				client = path;
			case NotShim:
				client = "haxe";
			case Wrapped(reason):
				client = "haxe";
				if (!clientReported) {
					clientReported = true;
					note(reason + "; compile-server requests start the Lix shim, which costs about 0.3 s more for each request");
				}
			case NotFound(reason):
				client = "haxe";
				if (!clientReported) {
					clientReported = true;
					warning(reason
						+ "; compile-server requests start `haxe` from PATH, which costs about 0.3 s more for each request when it is the Lix shim");
				}
		}
	}

	function fallback(context:ProjectContext, digest:String, callback:Bool->Bool->Void, message:String):Void {
		fallbackDigest = digest;
		warning(message + "; this development session will compile directly");
		if (child != null) {
			stopOwned(() -> callback(false, false));
		} else {
			cleanupLease();
			callback(false, false);
		}
	}

	function reservePort(callback:Null<Int>->Void):Void {
		final reservation = Net.createServer();
		var settled = false;
		reservation.once(ServerEvent.Error, _ -> {
			if (!settled) {
				settled = true;
				callback(null);
			}
		});
		reservation.listen(0, "127.0.0.1", () -> {
			if (settled) {
				return;
			}
			final selected = reservation.address().port;
			reservation.close(() -> {
				if (!settled) {
					settled = true;
					callback(selected);
				}
			});
		});
	}

	function claimLease(context:ProjectContext):Bool {
		final runtime = runtimeRoot(context);
		cookiePath = Path.join(runtime, "compiler-server.json");
		if (!Fs.existsSync(cookiePath)) {
			return true;
		}
		try {
			final existingBytes = Fs.readFileSync(cookiePath);
			final existing = OwnershipJson.parseCanonical(existingBytes, "compiler server lease");
			if (ProjectContract.string(existing, "schema", "compiler server lease") != "wordpress-hx.compiler-server-lease.v1"
				|| ProjectContract.string(existing, "projectRootDigest", "compiler server lease") != rootDigest(context)) {
				warning("the project Haxe cache lease is malformed or belongs to a moved project; direct compilation is safer");
				return false;
			}
			final ownerPid = ProjectContract.integer(existing, "ownerPid", "compiler server lease");
			if (ProcessLiveness.alive(ownerPid)) {
				warning("another live development command owns the project Haxe cache lease; this session will compile directly");
				return false;
			}
			final abandoned = [existing];
			if (ProjectContract.has(existing, "requestServers", "compiler server lease")) {
				for (server in ProjectContract.array(existing, "requestServers", "compiler server lease")) {
					abandoned.push(server);
				}
			}
			for (server in abandoned) {
				stopAbandonedServer(ProjectContract.integer(server, "serverPid", "compiler server lease"),
					ProjectContract.integer(server, "port", "compiler server lease"));
			}
			Fs.unlinkSync(cookiePath);
			return true;
		} catch (_:haxe.Exception) {
			warning("the project Haxe cache lease could not be authenticated; this session will compile directly");
			return false;
		}
	}

	function writeLease(context:ProjectContext, selected:Int, digest:String, serverPid:Int):Void {
		if (cookiePath == null) {
			throw "compiler lease path is unavailable";
		}
		final document = OwnershipJson.object([
			"schema" => "wordpress-hx.compiler-server-lease.v1",
			"compatibilityDigest" => digest,
			"ownerPid" => NodeGlobals.process().pid,
			"port" => selected,
			"processOwnership" => "owned",
			"projectRootDigest" => rootDigest(context),
			"serverPid" => serverPid
		]);
		cookieBytes = OwnershipJson.encodeDocument(document);
		Fs.writeFileSync(cookiePath, cookieBytes, {flag: "wx", mode: 0x180});
	}

	/** Name the running request servers in the lease too, so that the next start stops them when this wphx dev is killed. */
	function updateLease():Void {
		final current = session;
		final path = cookiePath;
		final written = cookieBytes;
		if (current == null || path == null || written == null) {
			return;
		}
		try {
			if (Buffer.compareBuffers(Fs.readFileSync(path), written) != 0) {
				return;
			}
			final servers = [
				for (server in current.requests.running())
					OwnershipJson.object(["kind" => server.kind, "port" => server.port, "serverPid" => server.pid])
			];
			final document = OwnershipJson.setField(OwnershipJson.parseCanonical(written, "compiler server lease"), "requestServers",
				OwnershipJson.array(servers));
			final bytes = OwnershipJson.encodeDocument(document);
			// A rename: a wphx dev killed here leaves the old lease or the new one, never a part of one.
			final next = path + ".next";
			Fs.writeFileSync(next, bytes, {mode: 0x180});
			Fs.renameSync(next, path);
			cookieBytes = bytes;
		} catch (_:haxe.Exception) {
			warning("the lease of the project's compile servers could not be updated; a wphx dev that is killed may leave some of them running");
		}
	}

	function runtimeRoot(context:ProjectContext):String {
		final state = ProjectFiles.requireDirectory(context.bootstrap.root, context.bootstrap.stateRoot, "project state root", "compiler-server");
		final runtime = Path.join(state, "runtime");
		if (!Fs.existsSync(runtime)) {
			Fs.mkdirSync(runtime, 0x1c0);
			runtimeCreated = true;
		} else {
			final stats = Fs.lstatSync(runtime);
			if (stats.isSymbolicLink() || !stats.isDirectory()) {
				throw "compiler runtime root is not a real directory";
			}
		}
		runtimePath = runtime;
		return runtime;
	}

	function stopOwned(callback:Void->Void):Void {
		final current = child;
		if (current == null) {
			cleanupLease();
			clearServer();
			callback();
			return;
		}
		stopping = true;
		terminate(current, childExited, () -> {
			cleanupLease();
			clearServer();
			callback();
		});
	}

	/**
		Drop a server that stopped answering or answered wrongly, without
		waiting for it: it stops as `stopOwned` stops one, and its private
		directory is removed once it has exited, because a hung server may still
		write into it.
	**/
	function abandon():Void {
		final current = child;
		final exited = childExited;
		final directory = session;
		if (directory != null) {
			// Now, and not with the directory: forceStop does not wait for that.
			directory.requests.stop();
		}
		session = null;
		cleanupLease();
		clearServer();
		if (current == null) {
			removeDirectory(directory);
			return;
		}
		terminate(current, exited, () -> removeDirectory(directory));
	}

	/**
		Stop `server` with its process group: SIGTERM, then SIGKILL once it
		has exited (the Lix shim stops the real Haxe server it started, but
		does not wait for it) or after STOP_TIMEOUT_MS; then `done`. Until then
		the server is in `terminating`, which `forceStop` kills at once.
	**/
	function terminate(server:SpawnedProcess, exited:Bool, done:Void->Void):Void {
		if (exited) {
			signalServer(server, "SIGKILL");
			done();
			return;
		}
		terminating.push(server);
		var completed = false;
		var killTimer:Null<Timer> = null;
		final finish = () -> {
			if (completed) {
				return;
			}
			completed = true;
			terminating.remove(server);
			if (killTimer != null) {
				killTimer.stop();
			}
			done();
			if (terminating.length == 0) {
				final callbacks = stoppedCallbacks;
				stoppedCallbacks = [];
				for (stopped in callbacks) {
					stopped();
				}
			}
		};
		server.once(ChildProcessEvent.Close, (_:Int, _:String) -> {
			signalServer(server, "SIGKILL");
			finish();
		});
		signalServer(server, "SIGTERM");
		killTimer = Timer.delay(() -> {
			if (!completed) {
				signalServer(server, "SIGKILL");
				Timer.delay(finish, 50);
			}
		}, STOP_TIMEOUT_MS);
	}

	/**
		Send `signal` to the server. Outside Windows it goes to the server's
		process group: `haxe` on PATH is often the Lix shim, a Node program that
		starts the real Haxe server as its child, and a signal to the shim alone
		can leave that child running. A group that is already gone is not an
		error.
	**/
	public static function signalServer(server:SpawnedProcess, signal:String):Void {
		final pid:Null<Int> = server.pid;
		try {
			if (NodeGlobals.process().platform == "win32" || pid == null) {
				server.kill(signal);
			} else {
				NodeGlobals.process().kill(-pid, signal);
			}
		} catch (_:haxe.Exception) {}
	}

	/**
		Stop the server of a lease whose owner has ended without stopping it
		(SIGKILL, a crash). The lease names the server's process ID, which
		leads the server's process group outside Windows, and its port. The
		group gets SIGKILL only while its leader is still that server: the
		process with the lease's ID, running with `--wait <port>` at the end of
		its command line, as `haxe --wait <port>` and the Lix shim do. Once the
		server has ended, its ID can name a group of another program. When the
		leader is gone but a process of the group still runs with `--wait`
		(the real Haxe server of a shim that was killed alone), wphx dev warns
		instead. A lease written by an earlier wphx, whose server led no group,
		names no group.
	**/
	function stopAbandonedServer(serverPid:Int, serverPort:Int):Void {
		if (NodeGlobals.process().platform == "win32" || serverPid <= 1 || !ProcessLiveness.alive(-serverPid)) {
			return;
		}
		final members = ProcessLiveness.groupMembers(serverPid);
		final waiting = ~/(^|\s)--wait(\s|$)/;
		if (members != null
			&& members.filter(member -> member.pid == serverPid
				&& StringTools.endsWith(StringTools.rtrim(member.command), " --wait " + serverPort))
				.length == 1) {
			try {
				NodeGlobals.process().kill(-serverPid, "SIGKILL");
			} catch (_:haxe.Exception) {}
			return;
		}
		if (members == null || members.filter(member -> waiting.match(member.command)).length > 0) {
			warning("a compile server of an earlier wphx dev in this project may still run in process group "
				+ serverPid
				+ ", which wphx could not confirm as that server; if it is, stop it with: kill -- -"
				+ serverPid);
		}
	}

	function cleanupLease():Void {
		if (cookiePath != null && cookieBytes != null && Fs.existsSync(cookiePath)) {
			try {
				final current = Fs.readFileSync(cookiePath);
				if (OwnershipJson.digest(current) == OwnershipJson.digest(cookieBytes)) {
					Fs.unlinkSync(cookiePath);
				}
			} catch (_:haxe.Exception) {}
		}
		cookieBytes = null;
		cookiePath = null;
		if (runtimeCreated && runtimePath != null && Fs.existsSync(runtimePath)) {
			try {
				if (Fs.readdirSync(runtimePath).length == 0) {
					Fs.rmdirSync(runtimePath);
				}
			} catch (_:haxe.Exception) {}
		}
		runtimePath = null;
		runtimeCreated = false;
	}

	function clearServer():Void {
		removeSession();
		child = null;
		port = null;
		compatibilityDigest = null;
		ready = false;
		stopping = false;
		childExited = false;
	}

	function removeSession():Void {
		final current = session;
		session = null;
		removeDirectory(current);
	}

	static function removeDirectory(directory:Null<CompileServerSession>):Void {
		if (directory != null) {
			try {
				directory.remove();
			} catch (_:haxe.Exception) {}
		}
	}

	static function serverDigest(context:ProjectContext):String {
		return ProjectContract.string(ProjectContract.fieldObject(context.effectiveInputs, "compileServer", "effective inputs"), "compatibilityDigest",
			"compile server");
	}

	static function rootDigest(context:ProjectContext):String {
		return OwnershipJson.digest(Buffer.from(context.bootstrap.root, "utf8"));
	}
}
