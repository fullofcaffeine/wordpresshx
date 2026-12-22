import haxe.macro.Expr;

class Stamped {
	public static macro function text(value:Expr):Expr {
		return macro $value + " " + Date.now().getTime();
	}
}
