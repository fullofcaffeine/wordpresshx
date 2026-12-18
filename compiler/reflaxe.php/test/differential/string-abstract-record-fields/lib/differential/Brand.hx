package differential;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
	Makes `Link` and `Html` values the way the WordPress SDK's compile-time
	macros make `ValidatedUrl` and `BlockContent`
	(`wordpress.hx.output._internal.OutputBrand`): it types the argument as
	a `String` and gives that same typed expression the abstract's type, in
	parentheses. No code is added, so on both targets the value is the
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
		return Context.storeTypedExpr({expr: TParenthesis(typed), pos: value.pos, t: Context.getType(path)});
	}
	#end
}
