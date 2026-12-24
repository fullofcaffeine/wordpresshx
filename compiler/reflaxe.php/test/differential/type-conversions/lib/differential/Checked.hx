package differential;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/** Text that a library checked: `Checks.of` makes one, and nothing converts a String to it. **/
abstract Checked(String) {}

class Checks {
	/** The literal `value` as a Checked, the way a library's macro gives an expression its type. **/
	public static macro function of(value:ExprOf<String>):ExprOf<Checked> {
		final typed = Context.typeExpr(value);
		return Context.storeTypedExpr({
			expr: TMeta({name: ":phpGivenType", params: [], pos: value.pos}, typed),
			pos: value.pos,
			t: Context.getType("differential.Checked")
		});
	}
}
