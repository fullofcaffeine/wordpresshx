package wordpresshx.cli.project;

import js.Syntax;
import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import wordpresshx.cli.NodeGlobals;

/** A process of a process group, as `ps` lists it. **/
typedef GroupMember = {
	final pid:Int;
	final command:String;
}

/** Whether a process that a lease or lock file names still runs. **/
class ProcessLiveness {
	/** What `startedAfter` found for `otherRuns`, by process ID and time. */
	static final started = new Map<String, Bool>();

	/**
		Whether another process, which wrote a file at `time`, still runs. A
		program that got the number of a stopped process does not count.
		`ps` runs once for each file, so this can be asked in a loop.
	**/
	public static function otherRuns(pid:Int, time:Float):Bool {
		if (pid == NodeGlobals.process().pid || !alive(pid)) {
			return false;
		}
		final key = pid + " " + time;
		final known = started.get(key);
		final later = known == null ? startedAfter(pid, time) : known;
		started.set(key, later);
		return !later;
	}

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
		Whether the process started after `time`, in milliseconds since 1970,
		as `ps` tells it (POSIX). A process that did cannot have written a file
		at that time. False when `ps` cannot tell.
	**/
	public static function startedAfter(pid:Int, time:Float):Bool {
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync("env", ["LC_ALL=C", "TZ=UTC", "ps", "-o", "lstart=", "-p", Std.string(pid)], {
			encoding: "utf8",
			shell: false,
			stdio: ["ignore", "pipe", "ignore"],
			timeout: 10000
		});
		// `ps` counts in seconds, and in UTC here: Node may still have the time zone from before a journey. The comparison with NaN, for a text that is no date, is false.
		return result.error == null && js.lib.Date.parse(StringTools.trim(Std.string(result.stdout)) + " UTC") > time + 2000;
	}

	/**
		The processes of process group `group` with their command lines, as
		`ps` lists them in full width (POSIX), or null when `ps` cannot list
		them.
	**/
	public static function groupMembers(group:Int):Null<Array<GroupMember>> {
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync("ps", ["-A", "-ww", "-o", "pid=", "-o", "pgid=", "-o", "args="], {
			encoding: "utf8",
			shell: false,
			stdio: ["ignore", "pipe", "ignore"],
			timeout: 10000
		});
		if (result.error != null || result.status != 0) {
			return null;
		}
		final line = ~/^\s*([0-9]+)\s+([0-9]+)\s+(.*)$/;
		final members:Array<GroupMember> = [];
		for (text in Std.string(result.stdout).split("\n")) {
			if (line.match(text) && Std.parseInt(line.matched(2)) == group) {
				final pid = Std.parseInt(line.matched(1));
				if (pid != null) {
					members.push({pid: pid, command: line.matched(3)});
				}
			}
		}
		return members;
	}
}
