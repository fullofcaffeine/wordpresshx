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
	#if macro
	/**
		The run-time rule as one PCRE pattern for PHP's `preg_replace` with an
		empty replacement. It matches the whole of a URL that the rule
		refuses, so `preg_replace` gives `""` for it, and nothing in a URL that
		the rule admits, which `preg_replace` gives back as it is.

		The rule admits a URL that:

		- starts with `https://` or `http://` (`i`: in any letter case), a
		  single `/` (not `//`), or `#`, as `Url.literal` requires;
		- holds only the bytes that WordPress's `esc_url` keeps
		  (`a-z`, `A-Z`, `0-9` and `-~+_.?#=!&;,/:%@$|*'()[]`, and every byte
		  from 0x80), so `esc_url` deletes nothing: a deleted `"` would turn
		  `/"/host` into `//host`. A space, a control character, a backslash,
		  `"`, `<`, `>`, `{`, `}`, `^` and a backquote are refused;
		- holds no `%0a` or `%0d` in any letter case, which `esc_url` deletes;
		- holds no `&#`: a browser decodes a numeric character reference in
		  the attribute, so `/&#47;host` or `/&#9;/host` would reach the URL
		  parser as `//host`. A named reference, such as `&sol;`, is written
		  by `esc_url` as text (`&#038;sol;`);
		- is at most 4,096 bytes long.

		So every URL it admits is one that `Url.literal` admits too, and
		`esc_url` changes an admitted URL only by writing `&` as `&#038;` and
		`'` as `&#039;`, which a browser reads back, and `[`, `]` as `%5B`,
		`%5D`, which is harmless.
		The length bound and the possessive repetition keep the match within
		PCRE's limits; without the `u` flag PCRE reads bytes, so a URL that is
		not valid UTF-8 does not make `preg_replace` fail either.
	**/
	public static inline final PATTERN = "~^(?!(?=.{0,4096}\\z)(?:https?://|/(?!/)|#)(?:[-a-z0-9\\x7e+_.?#=!;,/:@$|*'()\\[\\]\\x80-\\xff]|&(?!#)|%(?!0[ad]))*+\\z).*\\z~is";
	#end

	/**
		`value`, a `String` known only when the page is made, such as what
		WordPress's `admin_url()` returns after its filters, as a
		`ValidatedUrl`: the PHP gives `value` when it passes the rule of
		`PATTERN` and `""` otherwise.

		The PHP is `preg_replace( PATTERN, '', strval( value ) )`. `strval`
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
		final check = Context.typeExpr(macro @:pos(value.pos) wordpress.hx.output._internal.UrlCheck.replace($v{PATTERN}, "",
			wordpress.hx.output._internal.UrlCheck.text($subject)));
		return OutputBrand.relabel(check, validatedUrl, value.pos);
	}
}
