package wordpresshx.cli.project;

import js.node.ChildProcess;
import js.node.Fs;
import js.node.child_process.ChildProcess as SpawnedProcess;
import js.node.child_process.ChildProcess.ChildProcessEvent;
import wordpresshx.cli.NodeGlobals;

/** One further compile server and the sets of defines that its requests had. `ready`: it has answered. */
private typedef RequestServer = {
	final process:SpawnedProcess;
	final pid:Int;
	final port:Int;
	final defines:Array<String>;
	var last:String;
	var ready:Bool;
	var exited:Bool;
}

/**
	The compile servers of a session beside the one of the typing compile:
	one for each other kind of request, started when the first request of that
	kind is sent.

	A Haxe 4.3.7 server has one macro interpreter for all its requests, but
	one cache of typed modules for each set of defines. When requests with
	different defines take turns on a server, each loads its own copy of the
	macro classes and replaces the other's; Haxe then resets the static
	variables of the newest copy only, while macros that were not replaced
	still use an old copy with the values of an earlier build. So the blocks
	of the build before were still registered (`WPX6111`). With one kind of
	request on each server, there is one copy. When the defines of a kind
	change, the server types everything again and all copies are new; only a
	return to defines that it had before would bring an old copy back, and
	then a new server takes over.
**/
class RequestServers {
	static inline final START_TIMEOUT_MS = 3000;
	static inline final PROBE_TIMEOUT_MS = 1000;
	static inline final FAILURE_PROBE_TIMEOUT_MS = 10000;

	/** After so many builds without a server that answers, a kind compiles directly for the rest of the session. */
	static inline final START_ATTEMPTS = 3;

	/** Prints a free loopback port; Node only reports the port of its own socket later, and a build does not wait. */
	static inline final PORT_SCRIPT = "const s = require('net').createServer(); s.listen(0, '127.0.0.1', () => { console.log(s.address().port); s.close(); });";

	/**
		Asks the server on a port for its version until it answers or the time
		is over, and prints the answer. It is one process for the whole wait: a
		terminal's Ctrl-C ends it, and so the build (CompileInterrupted), while
		one that comes between two short processes would end neither.
	**/
	static inline final WAIT_SCRIPT = "const [client, port, wait, each] = process.argv.slice(1); const end = Date.now() + Number(wait); "
		+ "const ask = () => require('child_process').execFile(client, ['--connect', port, '-version'], {timeout: Number(each)}, (error, out, err) => { "
		+ "if (!error && /^[0-9]+[.][0-9]+[.]/.test((out + err).trim())) console.log((out + err).trim()); "
		+ "else if (Date.now() < end) setTimeout(ask, 50); }); ask();";

	final context:ProjectContext;

	/** The executable that sends the requests (ManagedCompiler.resolveClient). */
	final client:String;

	final warning:String->Void;

	/** A warning that a server answered without compiling. */
	final wrong:String->Void;

	/** Called when a server was started or stopped, so that the lease names the running ones. */
	final changed:Void->Void;

	final servers = new Map<String, RequestServer>();

	/** For each kind, how many builds in a row found no server that answers. */
	final attempts = new Map<String, Int>();

	public function new(context:ProjectContext, client:String, warning:String->Void, wrong:String->Void, changed:Void->Void) {
		this.context = context;
		this.client = client;
		this.warning = warning;
		this.wrong = wrong;
		this.changed = changed;
	}

	/**
		Run one Haxe compile through the server of its `kind`. `sender` sends
		it; `haxe` runs it when there is no server. `output` is a path that
		only a complete compile of this kind leaves, and `clean` empties the
		place of the compile's output.

		A Haxe server can answer with status 0 without compiling: when its
		working directory is gone, or when it dies during the request. So a
		passing answer counts only with `output`. Without it, or when the
		server is gone, the server is stopped, the same compile runs directly,
		and the next build starts a new server. A compile that hit its time
		limit also loses its server, but does not run again.
	**/
	public function run(kind:String, sender:String, haxe:String, arguments:Array<String>, options:ChildProcessSpawnSyncOptions, output:String,
			clean:Void->Void):ChildProcessSpawnSyncResult {
		final port = connect(kind, arguments);
		clean();
		if (port == null) {
			return ChildProcess.spawnSync(haxe, arguments, options);
		}
		final result = ChildProcess.spawnSync(sender, ["--connect", Std.string(port)].concat(arguments), options);
		if (CompileInterrupted.signalOf(result) != null) {
			return result;
		}
		if (result.error != null) {
			drop(kind);
			return result;
		}
		if (result.status == 0 && Fs.existsSync(output)) {
			return result;
		}
		if (result.status == 0) {
			wrong("the compile server answered the "
				+ kind
				+ " compile without compiling; this build runs that compile directly and the next build starts a new server for it");
		} else if (version(port, FAILURE_PROBE_TIMEOUT_MS) == null) {
			warning("the compile server for the "
				+ kind
				+ " compile stopped responding; this build runs that compile directly and the next build starts a new server for it");
		} else {
			// The project's own error.
			return result;
		}
		// Stopped first: it may still write the output that the direct compile writes.
		drop(kind);
		clean();
		return ChildProcess.spawnSync(haxe, arguments, options);
	}

	/** The kind, process ID and port of each running server. */
	public function running():Array<{final kind:String; final pid:Int; final port:Int;}> {
		final kinds = [for (kind in servers.keys()) kind];
		kinds.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		final found:Array<{final kind:String; final pid:Int; final port:Int;}> = [];
		for (kind in kinds) {
			final server = servers.get(kind);
			if (server != null && !server.exited) {
				found.push({kind: kind, pid: server.pid, port: server.port});
			}
		}
		return found;
	}

	/** Stop every server at once: they hold nothing but their caches. */
	public function stop():Void {
		for (server in servers) {
			ManagedCompiler.signalServer(server.process, "SIGKILL");
		}
		servers.clear();
	}

	/** The port of the server for a compile of `kind` with `arguments`, started when needed; null when none answers. */
	function connect(kind:String, arguments:Array<String>):Null<Int> {
		final defines = definesOf(arguments);
		final current = servers.get(kind);
		if (current != null && (current.exited || (current.last != defines && current.defines.indexOf(defines) >= 0))) {
			drop(kind);
		}
		final failures = attempts.exists(kind) ? attempts.get(kind) : 0;
		if (failures != null && failures >= START_ATTEMPTS) {
			return null;
		}
		// One that was too slow for the build before may answer by now.
		var server = servers.get(kind);
		if (server == null) {
			server = spawn(kind);
		}
		if (server == null || !(server.ready || answers(server))) {
			final failed = (failures == null ? 0 : failures) + 1;
			attempts.set(kind, failed);
			if (failed == START_ATTEMPTS) {
				drop(kind);
			}
			warning("the compile server for the "
				+ kind
				+ " compile did not start in time; "
				+ (failed == START_ATTEMPTS ? "this development session runs that compile directly" : "this build runs that compile directly"));
			return null;
		}
		attempts.remove(kind);
		server.ready = true;
		if (server.last != defines) {
			server.defines.push(defines);
			server.last = defines;
		}
		return server.port;
	}

	function drop(kind:String):Void {
		final server = servers.get(kind);
		if (server != null) {
			// Also when it exited: the real Haxe server of a Lix shim that exited may still run.
			ManagedCompiler.signalServer(server.process, "SIGKILL");
			servers.remove(kind);
			changed();
		}
	}

	function spawn(kind:String):Null<RequestServer> {
		final reserved = node(PORT_SCRIPT, []);
		final port = Std.parseInt(StringTools.trim(Std.string(reserved.stdout)));
		if (port == null) {
			return null;
		}
		final spawned = try ManagedCompiler.spawnWaiting(context, port) catch (_:haxe.Exception) return null;
		final pid:Null<Int> = spawned.pid;
		if (pid == null) {
			spawned.once(ChildProcessEvent.Error, _ -> {});
			return null;
		}
		final server:RequestServer = {
			process: spawned,
			pid: pid,
			port: port,
			defines: [],
			last: "",
			ready: false,
			exited: false
		};
		spawned.once(ChildProcessEvent.Error, _ -> server.exited = true);
		spawned.once(ChildProcessEvent.Exit, (_:Int, _:String) -> server.exited = true);
		servers.set(kind, server);
		// Before the wait for its answer: a wphx dev killed meanwhile leaves the server to the next start.
		changed();
		return server;
	}

	/** Wait until the server answers with the project's Haxe version and still runs; false after START_TIMEOUT_MS. */
	function answers(server:RequestServer):Bool {
		final expected = try LixHaxeBinary.lockedVersion(context) catch (_:haxe.Exception) return false;
		final waited = node(WAIT_SCRIPT, [
			client,
			Std.string(server.port),
			Std.string(START_TIMEOUT_MS),
			Std.string(PROBE_TIMEOUT_MS)
		]);
		return CompilerRunner.versionOf(waited) == expected && runs(server);
	}

	/**
		Whether the server's own process runs, so that another program's server
		on the port is not taken for it. Its exit event comes only after the
		build, and until then its process ID stays; `ps` tells an ended process
		by its command line. Windows has no `ps`.
	**/
	static function runs(server:RequestServer):Bool {
		if (NodeGlobals.process().platform == "win32") {
			return true;
		}
		final members = ProcessLiveness.groupMembers(server.pid);
		return members == null
			|| Lambda.exists(members, member -> member.pid == server.pid
				&& StringTools.endsWith(StringTools.rtrim(member.command), " --wait " + server.port));
	}

	/** The version that the server on `port` reports, or null; an interrupted question ends the build. */
	function version(port:Int, timeout:Int):Null<String> {
		final result = CompilerRunner.askVersion(context, client, port, timeout);
		CompileInterrupted.check(result, "the start of a compile server", "haxe-typing-and-plan");
		return CompilerRunner.versionOf(result);
	}

	/** Run a script in the project root, where the Lix shim finds the project's Haxe. */
	function node(script:String, arguments:Array<String>):ChildProcessSpawnSyncResult {
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(NodeGlobals.process().execPath, ["-e", script, "--"].concat(arguments), {
			cwd: context.bootstrap.root,
			encoding: "utf8",
			timeout: FAILURE_PROBE_TIMEOUT_MS,
			stdio: ["ignore", "pipe", "pipe"]
		});
		CompileInterrupted.check(result, "the start of a compile server", "haxe-typing-and-plan");
		return result;
	}

	/** Haxe keeps one module cache for each set of defines. */
	static function definesOf(arguments:Array<String>):String {
		final defines = [
			for (index in 1...arguments.length)
				if (arguments[index - 1] == "-D") arguments[index]
		];
		defines.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		return defines.join("\n");
	}
}
