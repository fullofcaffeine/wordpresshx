package checks;

import haxe.macro.Expr;

/** As `Once`, for a migration written in place: pure on its first expansion, the clock after that. */
class OnceMigration {
	#if macro
	static var expansions = 0;
	#end

	public static macro function label():Expr {
		expansions++;
		return expansions == 1 ? macro "first migration" : macro Std.string(Date.now().getTime());
	}
}
