package wordpresshx.cli;

import js.Syntax;
import js.node.Process;

@:jsRequire("module")
private extern class NodeModule {
	static final builtinModules:Array<String>;
}

/** Typed access to the Node process global without deprecated inline interop. **/
class NodeGlobals {
	public static inline function process():Process {
		return Syntax.code("process");
	}

	/** The objects and functions that this Node gives to every program, and its modules as `node:path`. */
	public static function names():Array<String> {
		final scope:{} = Syntax.code("globalThis");
		return js.lib.Object.getOwnPropertyNames(scope).concat([for (name in NodeModule.builtinModules) "node:" + name]);
	}
}
