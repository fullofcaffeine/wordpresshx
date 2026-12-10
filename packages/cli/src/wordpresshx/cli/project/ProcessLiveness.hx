package wordpresshx.cli.project;

import js.Syntax;

/** Whether a process that a lease or lock file names still runs. **/
class ProcessLiveness {
	/**
		Whether a process with this ID exists and this user may signal it.
		Node checks that with `process.kill(pid, 0)`, but hxnodejs types the
		signal of `Process.kill` as a `String`, so signal 0 cannot be passed
		through the typed API. The call sends no signal; it throws when the
		process is gone (or belongs to another user), which counts as gone.
		It lives outside `NodeGlobals`, which the ownership code imports and
		keeps free of other raw JavaScript.
	**/
	public static function alive(pid:Int):Bool {
		try {
			Syntax.code("process.kill({0}, 0)", pid);
			return true;
		} catch (_:haxe.Exception) {
			return false;
		}
	}
}
