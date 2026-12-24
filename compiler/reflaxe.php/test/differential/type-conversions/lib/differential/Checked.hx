package differential;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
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

	/** The text of a Checked. The inner metadata keeps the type that this macro saw, for when Haxe inlines the call. **/
	public static macro function text(value:ExprOf<Checked>):ExprOf<String> {
		final typed = Context.typeExpr(value);
		final checked:TypedExpr = {expr: TMeta({name: ":differentialChecked", params: [], pos: value.pos}, typed), pos: value.pos, t: typed.t};
		return Context.storeTypedExpr({
			expr: TMeta({name: ":phpGivenType", params: [], pos: value.pos}, checked),
			pos: value.pos,
			t: Context.getType("String")
		});
	}
}
