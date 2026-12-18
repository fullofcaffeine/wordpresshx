package wordpress.hx.output;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import wordpress.hx.output._internal.OutputBrand;

using StringTools;
#end

/** Creates `ValidatedUrl` values. **/
class Url {
	/**
		A URL literal checked at compile time.

		The literal must start with `https://`, `http://`, a single `/`, or
		`#`, and must not contain whitespace, control characters, or a
		backslash. Anything else is a compile error at the literal.
	**/
	public static macro function literal(value:ExprOf<String>):ExprOf<ValidatedUrl> {
		final validatedUrl = Context.getType("wordpress.hx.output.ValidatedUrl");
		final text = switch value.expr {
			// A single-quoted string with `$` interpolates: it is not a literal.
			case EConst(CString(text, SingleQuotes)) if (text.indexOf("$") >= 0):
				return OutputBrand.reject("WPXHXX2022 Url.literal requires a string literal without interpolation", value.pos, validatedUrl);
			case EConst(CString(text, _)): text;
			default:
				return OutputBrand.reject("WPXHXX2022 Url.literal requires a string literal; a run-time URL needs a run-time validator", value.pos,
					validatedUrl);
		}
		final rejection = literalRejection(text);
		if (rejection != null) {
			return OutputBrand.reject('WPXHXX2021 URL literal "$text" $rejection', value.pos, validatedUrl);
		}
		return OutputBrand.relabel({expr: TConst(TString(text)), pos: value.pos, t: Context.getType("String")}, validatedUrl, value.pos);
	}

	#if macro
	/**
		Why a URL literal is not admitted, or null when it is.

		Server HXX applies the same rule to a literal `href`, `src`, `action`,
		or `formaction` value. Rejecting backslashes matters because browsers
		read `/\host` as the protocol-relative `//host`.
	**/
	public static function literalRejection(value:String):Null<String> {
		if (~/[\x00-\x20\x7f\\]/.match(value)) {
			return "contains whitespace, a control character, or a backslash";
		}
		final lower = value.toLowerCase();
		if (lower.startsWith("https://")
			|| lower.startsWith("http://")
			|| (value.startsWith("/") && !value.startsWith("//"))
			|| value.startsWith("#")) {
			return null;
		}
		return "must start with https://, http://, a single /, or #";
	}

	/**
		The rule of `literalRejection` as one PCRE pattern for PHP's
		`preg_replace` with an empty replacement. It matches the whole of a
		URL that the rule refuses, so `preg_replace` gives `""` for it, and
		nothing in a URL that the rule admits, which `preg_replace` gives back
		as it is.

		The negative lookahead admits a URL that starts with `https://` or
		`http://` (`i`: in any letter case), a single `/` or `#`, and whose
		every byte from there to the end of the subject (`\z`) is not an
		ASCII space or control character (U+0000 to U+0020, U+007F) or a
		backslash (`\x5c`). Without the `u` flag PCRE reads bytes, so a URL
		that is not valid UTF-8 is matched and does not make `preg_replace`
		fail. `.*\z` with `s` covers every byte, line breaks too, and `^`
		without `m` matches only at the start.
	**/
	public static inline final RULE_PATTERN = "~^(?!(?:https?://|/(?!/)|#)[^\\x00-\\x20\\x7f\\x5c]*\\z).*\\z~is";
	#end
}
