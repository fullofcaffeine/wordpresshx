package wordpress.hx.output;

#if macro
import haxe.io.Bytes;
import haxe.macro.Context;
import haxe.macro.Expr;
import wordpress.hx.output._internal.OutputBrand;
import wordpress.hx.output._internal.UrlRule;

using StringTools;
#end

/** Creates `ValidatedUrl` values. **/
class Url {
	/**
		A URL literal checked at compile time.

		The literal must pass the rule that generated PHP applies to a URL
		known only at run time (`wordpress.hx.output._internal.UrlRule`): it
		starts with `https://`, `http://`, a single `/`, or `#`; it holds only
		the bytes that WordPress's `esc_url` keeps, and no `%0a`, `%0d` or
		`&#`; and it is at most 4,096 bytes long. Anything else is a compile
		error at the literal.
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
			return OutputBrand.reject('WPXHXX2021 URL literal "${printable(text)}" $rejection', value.pos, validatedUrl);
		}
		return OutputBrand.relabel({expr: TConst(TString(text)), pos: value.pos, t: Context.getType("String")}, validatedUrl, value.pos);
	}

	#if macro
	// `UrlRule.PATTERN` without PHP's delimiters, with its flags.
	static final delimiter = UrlRule.PATTERN.lastIndexOf("~");
	static final flags = UrlRule.PATTERN.substr(delimiter + 1);
	static final refused = new EReg(UrlRule.PATTERN.substring(1, delimiter), flags);
	static final units = new EReg("^" + UrlRule.UNIT + "*+", flags);

	/**
		Why a URL literal is not admitted, or null when it is.

		Server HXX applies the same rule to a literal `href`, `src`, `action`,
		or `formaction` value. The verdict is `UrlRule.PATTERN`'s, the pattern
		that generated PHP applies at run time. PHP's PCRE reads the pattern
		without the `u` flag, so it matches bytes; Haxe's macro interpreter
		matches characters. So the check matches the UTF-8 bytes of the
		literal, one character from U+0000 to U+00FF for each byte, which
		gives PHP's verdict.
	**/
	public static function literalRejection(value:String):Null<String> {
		final bytes = Bytes.ofString(value);
		final url = [for (index in 0...bytes.length) String.fromCharCode(bytes.get(index))].join("");
		if (!refused.match(url)) {
			return null;
		}
		if (bytes.length > UrlRule.MAX_BYTES) {
			return 'is ${bytes.length} bytes long, more than the ${UrlRule.MAX_BYTES} that the URL rule admits; shorten it';
		}
		// The first byte that is not one of the rule's units, if there is one.
		units.match(url);
		final at = units.matchedPos().len;
		if (at < url.length) {
			final position = 'at byte ${at + 1}';
			return switch url.fastCodeAt(at) {
				case "%".code:
					'contains ${url.substr(at, 3)} $position, an encoded line break that esc_url deletes; remove it';
				case "&".code:
					'contains &# $position, the start of a character reference, which a browser decodes; write the character itself';
				case byte:
					final name = if (byte == " ".code) {
						"a space";
					} else if (byte < 0x20 || byte == 0x7f) {
						'the control character U+${byte.hex(4)}';
					} else {
						String.fromCharCode(byte);
					}
					// No URL that the rule admits starts with a refused byte, and
					// the rule refuses some percent-encoded bytes too (%0A, %0D).
					final encoded = "%" + byte.hex(2);
					final fix = at == 0 || refused.match("/" + encoded) ? "remove it" : 'write it as $encoded';
					'contains $name $position, which esc_url does not keep; $fix';
			}
		}
		return "must start with https://, http://, a single /, or #";
	}

	/**
		`value` with each control character written as its Haxe escape
		`\xNN`, so that a message that quotes a refused literal stays on one
		line.
	**/
	public static function printable(value:String):String {
		return ~/[\x00-\x1f\x7f]/g.map(value, control -> "\\x" + control.matched(0).fastCodeAt(0).hex(2));
	}
	#end
}
