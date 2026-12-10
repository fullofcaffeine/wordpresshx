package wordpresshx.cli.project;

import js.Syntax;
import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;

/** Whether a process that a lease or lock file names still runs. **/
class ProcessLiveness {
	/**
		Whether a process with this ID exists and this user may signal it.
		Node checks that with `process.kill(pid, 0)`, but hxnodejs types the
		signal of `Process.kill` as a `String`, so signal 0 cannot be passed
		through the typed API. The call sends no signal; it throws when the
		process is gone (or belongs to another user), which counts as gone.
		A negative ID names a process group (POSIX): whether any process of
		that group still runs. It lives outside `NodeGlobals`, which the
		ownership code imports and keeps free of other raw JavaScript.
	**/
	public static function alive(pid:Int):Bool {
		try {
			Syntax.code("process.kill({0}, 0)", pid);
			return true;
		} catch (_:haxe.Exception) {
			return false;
		}
	}

	/**
		The command lines of the processes in process group `group`, as `ps`
		lists them (POSIX), or null when `ps` cannot list them.
	**/
	public static function groupCommands(group:Int):Null<Array<String>> {
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync("ps", ["-A", "-o", "pgid=", "-o", "args="], {
			encoding: "utf8",
			shell: false,
			stdio: ["ignore", "pipe", "ignore"],
			timeout: 10000
		});
		if (result.error != null || result.status != 0) {
			return null;
		}
		final line = ~/^\s*([0-9]+)\s+(.*)$/;
		return [
			for (text in Std.string(result.stdout).split("\n"))
				if (line.match(text) && Std.parseInt(line.matched(1)) == group) line.matched(2)
		];
	}
}
