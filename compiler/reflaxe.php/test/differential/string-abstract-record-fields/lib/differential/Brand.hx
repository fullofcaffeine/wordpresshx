package differential;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
	Makes `Link` and `Html` values the way a downstream library's
	compile-time macros make its checked-URL and trusted-HTML values:
	it types the argument as
	a `String` and gives that same typed expression the abstract's type, with
	the metadata that reflaxe.php asks for. No code is added, so on both targets the value is the
	string itself.
**/
class Brand {
	public static macro function link(value:ExprOf<String>):ExprOf<Link> {
		return relabel(value, "differential.Link");
	}

	public static macro function html(value:ExprOf<String>):ExprOf<Html> {
		return relabel(value, "differential.Html");
	}

	#if macro
	static function relabel(value:Expr, path:String):Expr {
		final typed = Context.typeExpr(value);
		if (!Context.unify(typed.t, Context.getType("String"))) {
			Context.error("Brand takes a String", value.pos);
		}
		return Context.storeTypedExpr({
			expr: TMeta({name: ":phpGivenType", params: [], pos: value.pos}, typed),
			pos: value.pos,
			t: Context.getType(path)
		});
	}
	#end
}
