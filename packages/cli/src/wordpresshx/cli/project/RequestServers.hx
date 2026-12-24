package wordpresshx.cli.project;

import js.node.ChildProcess;
import js.node.child_process.ChildProcess as SpawnedProcess;
import js.node.child_process.ChildProcess.ChildProcessEvent;
import wordpresshx.cli.NodeGlobals;

/** One further compile server and the sets of defines that its requests had. */
private typedef RequestServer = {
	final process:SpawnedProcess;
	final pid:Int;
	final port:Int;
	final defines:Array<String>;
	var last:String;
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
	static inline final START_PROBE_TIMEOUT_MS = 1000;
	static inline final FAILURE_PROBE_TIMEOUT_MS = 10000;

	/** Prints a free loopback port; Node only reports the port of its own socket later, and a build does not wait. */
	static inline final PORT_SCRIPT = "const s = require('net').createServer(); s.listen(0, '127.0.0.1', () => { console.log(s.address().port); s.close(); });";

	final context:ProjectContext;

	/** The executable that sends the requests (ManagedCompiler.resolveClient). */
	final client:String;

	final warning:String->Void;

	/** Called when a server was started or stopped, so that the lease names the running ones. */
	final changed:Void->Void;

	final servers = new Map<String, RequestServer>();

	/** The kinds whose server did not start; they compile directly for the rest of the session. */
	final direct:Array<String> = [];

	/** Whether a request of the current build found its server gone. */
	public var lost(default, null) = false;

	public function new(context:ProjectContext, client:String, warning:String->Void, changed:Void->Void) {
		this.context = context;
		this.client = client;
		this.warning = warning;
		this.changed = changed;
	}

	/** Start of a build: no request of it has failed yet. */
	public function begin():Void {
		lost = false;
	}

	/**
		The arguments that send a compile with `arguments` to the server of
		its `kind`, which is started when needed; empty when it does not start,
		and the compile then runs directly.
	**/
	public function connect(kind:String, arguments:Array<String>):Array<String> {
		final defines = definesOf(arguments);
		final current = servers.get(kind);
		if (current != null) {
			if (!current.exited && (current.last == defines || current.defines.indexOf(defines) < 0)) {
				if (current.last != defines) {
					current.defines.push(defines);
					current.last = defines;
				}
				return ["--connect", Std.string(current.port)];
			}
			drop(kind);
		}
		if (direct.indexOf(kind) >= 0) {
			return [];
		}
		final started = start(kind, defines);
		if (started == null) {
			direct.push(kind);
			warning("the compile server for the " + kind + " compile did not start; this development session runs that compile directly");
			return [];
		}
		return ["--connect", Std.string(started.port)];
	}

	/** After a failed request: replace the server of `kind` when it no longer answers; most failures are the project's own errors. */
	public function failed(kind:String):Void {
		final current = servers.get(kind);
		if (current != null && CompilerRunner.serverVersion(context, client, current.port, FAILURE_PROBE_TIMEOUT_MS) == null) {
			lost = true;
			drop(kind);
		}
	}

	/** The process ID and port of each running server. */
	public function running():Array<{final pid:Int; final port:Int;}> {
		final kinds = [for (kind in servers.keys()) kind];
		kinds.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		final found:Array<{final pid:Int; final port:Int;}> = [];
		for (kind in kinds) {
			final server = servers.get(kind);
			if (server != null && !server.exited) {
				found.push({pid: server.pid, port: server.port});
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

	function drop(kind:String):Void {
		final server = servers.get(kind);
		if (server != null) {
			// Also when it exited: the real Haxe server of a Lix shim that exited may still run.
			ManagedCompiler.signalServer(server.process, "SIGKILL");
			servers.remove(kind);
			changed();
		}
	}

	function start(kind:String, defines:String):Null<RequestServer> {
		final reserved:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(NodeGlobals.process().execPath, ["-e", PORT_SCRIPT], {
			encoding: "utf8",
			timeout: FAILURE_PROBE_TIMEOUT_MS,
			stdio: ["ignore", "pipe", "ignore"]
		});
		CompileInterrupted.check(reserved, "the start of a compile server", "haxe-typing-and-plan");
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
			defines: [defines],
			last: defines,
			exited: false
		};
		spawned.once(ChildProcessEvent.Error, _ -> server.exited = true);
		spawned.once(ChildProcessEvent.Exit, (_:Int, _:String) -> server.exited = true);
		servers.set(kind, server);
		// Before the wait for its answer: a wphx dev killed meanwhile leaves the server to the next start.
		changed();
		final startedAt = Date.now().getTime();
		while (Date.now().getTime() - startedAt < START_TIMEOUT_MS) {
			if (CompilerRunner.serverVersion(context, client, port, START_PROBE_TIMEOUT_MS) != null) {
				return server;
			}
		}
		drop(kind);
		return null;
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
