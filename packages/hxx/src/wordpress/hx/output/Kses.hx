package wordpress.hx.output;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import wordpress.hx.output._internal.OutputBrand;
#end

/** Creates policy-branded rich HTML for server HXX children. **/
class Kses {
	/**
		Marks `html` for WordPress' post-content KSES policy.

		Server HXX writes the result through `wp_kses_post`, so tags and
		attributes that policy does not allow are removed when the markup is
		rendered, not when this is called.
	**/
	public static macro function postContent(html:ExprOf<String>):ExprOf<KsesHtml<PostContentPolicy>> {
		final contract = Context.resolveType(macro :wordpress.hx.output.KsesHtml<wordpress.hx.output.PostContentPolicy>, html.pos);
		final typed = Context.typeExpr(html);
		if (OutputBrand.identity(typed.t) != "String") {
			return OutputBrand.reject('WPXHXX2050 Kses.postContent expects String, found ${OutputBrand.describe(typed.t)}', html.pos, contract);
		}
		return OutputBrand.relabel(typed, contract, html.pos);
	}
}
