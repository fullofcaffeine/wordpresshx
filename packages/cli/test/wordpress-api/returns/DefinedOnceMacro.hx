package;

import haxe.macro.Context;
import haxe.macro.Type;

/** Defines a type each time Haxe reads a use of `DefinedOnce`. A second time is an error. **/
final class DefinedOnceMacro {
	public static function build():Type {
		Context.defineType(macro class DefinedOnceResult {});
		return Context.getType("DefinedOnceResult");
	}
}
