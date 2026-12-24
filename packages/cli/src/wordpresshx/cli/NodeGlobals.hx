package wordpresshx.cli;

import js.Syntax;
import js.node.Process;

/** Typed access to the Node process global without deprecated inline interop. **/
class NodeGlobals {
	public static inline function process():Process {
		return Syntax.code("process");
	}

	/** The names of the objects and functions that this Node gives to every program. */
	public static function names():Array<String> {
		final scope:{} = Syntax.code("globalThis");
		return js.lib.Object.getOwnPropertyNames(scope);
	}
}
