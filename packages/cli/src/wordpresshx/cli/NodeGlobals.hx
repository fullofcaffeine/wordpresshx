package wordpresshx.cli;

import js.Syntax;
import js.node.Process;

/** Typed access to the Node process global without deprecated inline interop. **/
class NodeGlobals {
	public static inline function process():Process {
		return Syntax.code("process");
	}

	/**
		Whether a process with this ID exists and this user may signal it.
		Node checks that with `process.kill(pid, 0)`, but hxnodejs types the
		signal of `Process.kill` as a `String`, so signal 0 cannot be passed
		through the typed API. The call sends no signal; it throws when the
		process is gone (or belongs to another user), which counts as gone.
	**/
	public static function processAlive(pid:Int):Bool {
		try {
			Syntax.code("process.kill({0}, 0)", pid);
			return true;
		} catch (_:haxe.Exception) {
			return false;
		}
	}
}
