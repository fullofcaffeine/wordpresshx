package checks;

import haxe.macro.Expr;

/**
	A macro that writes pure code the first time it is expanded and reads the
	clock after that. The builder types each save view once, so the check
	reads the code that is registered: a second typing would either be
	checked (and refused) or registered (and show `Date` in the output).
**/
class Once {
	#if macro
	static var expansions = 0;
	#end

	public static macro function label():Expr {
		expansions++;
		return expansions == 1 ? macro "first expansion" : macro Std.string(Date.now().getTime());
	}
}
