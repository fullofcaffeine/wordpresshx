package wordpress.hx.output._internal;

import wordpress.hx.output.ValidatedUrl;
#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
	The run-time producer of `ValidatedUrl` (ADR-012, amendment of
	2026-12-18), for SDK macros that expand in the markup package, such as
	`SettingsPage.url`. A macro of the WordPressHx project API cannot import
	this package, which is on the class path only where a project has a
	markup package, so it writes a call of `of` instead.
**/
class CheckedUrl {
	/**
		`value`, a `String` known only when the page is made, such as what
		WordPress's `admin_url()` returns after its filters, as a
		`ValidatedUrl`: the PHP gives `value` when it passes the rule of
		`UrlRule.PATTERN` and `""` otherwise.

		The PHP is `preg_replace( UrlRule.PATTERN, '', strval( value ) )`. `strval`
		makes what a filter returned in place of a string, such as `null`,
		into a string (`""`, or text that the rule refuses), so that the
		strictly typed generated file does not stop with a `TypeError`. PHP
		evaluates `value` once, so the URL that was checked is the URL that
		markup writes, which still goes through `esc_url`. Only `esc_url`'s
		own `clean_url` filter, which runs after the check in every `esc_url`
		call of the site, is outside that. Only reflaxe.php compiles the call,
		so it is for the markup package.
	**/
	public static macro function of(value:ExprOf<String>):ExprOf<ValidatedUrl> {
		final typed = Context.typeExpr(value);
		final validatedUrl = Context.getType("wordpress.hx.output.ValidatedUrl");
		if (OutputBrand.identity(typed.t) != "String") {
			return OutputBrand.reject('internal error: only a String can be checked as a URL, not ${OutputBrand.describe(typed.t)}', value.pos, validatedUrl);
		}
		final subject = Context.storeTypedExpr(typed);
		final check = Context.typeExpr(macro @:pos(value.pos) wordpress.hx.output._internal.UrlCheck.replace($v{UrlRule.PATTERN}, "",
			wordpress.hx.output._internal.UrlCheck.text($subject)));
		return OutputBrand.relabel(check, validatedUrl, value.pos);
	}
}
