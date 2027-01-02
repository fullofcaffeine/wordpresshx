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
		starts with `https://`, `http://`, a single `/`, `?`, `#`, `mailto:`,
		`tel:` or `sms:`, or is a PHP file such as `index.php?p=3`; it holds
		only spaces and the bytes that WordPress's `esc_url` keeps, and no
		`%0a`, `%0d`, `&#` or `&amp;#`. In a query, fragment or relative PHP
		link, `/?` must precede the first raw colon. The limit is 8,192 bytes. At run
		time the rule takes away white space around a URL; in a literal that
		is an error. Anything else is a compile error at the literal.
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
	static final start = new EReg("^" + UrlRule.START, flags);
	static final relative = new EReg("^" + UrlRule.RELATIVE, flags);
	static final units = new EReg("^" + UrlRule.UNIT + "*+", flags);
	static final around = new EReg("^" + UrlRule.AROUND + "++", flags);
	static final contact = new EReg("^" + UrlRule.CONTACT, flags);
	static final wrongStart = "must start with https://, http://, mailto:, tel:, sms:, a single /, ? or #, or be a PHP file such as index.php";

	/** Whether an admitted URL opens a mail, phone or message program, which only the `href` of a link does. **/
	public static function isContact(url:String):Bool {
		return contact.match(url);
	}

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
		// The first byte that is not one of the rule's units, if there is one, or the white space that starts the URL.
		units.match(url);
		final at = around.match(url) ? 0 : units.matchedPos().len;
		final refusedByte = at < url.length ? url.fastCodeAt(at) : -1;
		// A wrong start is named first, unless the first byte is a refused
		// byte, which can only be removed: no URL that the rule admits starts
		// with one.
		if (!start.match(url) && (at > 0 || refusedByte == -1 || refusedByte == "%".code || refusedByte == "&".code)) {
			if (relative.match(url)) {
				return 'contains : at byte ${url.indexOf(":") + 1}, which would make WordPress discard the link. Write the colon as %3A';
			}
			return ~/^https?:\/\/[^\/?#]* /i.match(url) ? "contains a space in its host, which the URL rule refuses; remove it" : wrongStart;
		}
		if (bytes.length > UrlRule.MAX_BYTES) {
			return 'is ${bytes.length} bytes long, more than the ${UrlRule.MAX_BYTES} that the URL rule admits; shorten it';
		}
		if (refusedByte != -1) {
			final position = 'at byte ${at + 1}';
			return switch refusedByte {
				case "%".code:
					'contains ${url.substr(at, 3)} $position, an encoded line break, which the URL rule refuses; remove it';
				case "&".code if (url.charAt(at + 1) == "#"):
					'contains &# $position, the start of a character reference, which the URL rule refuses; write the character percent-encoded instead';
				case "&".code:
					'contains ${url.substr(at, 6)} $position, an escaped character reference, which the URL rule refuses; ' +
					"write the character percent-encoded instead";
				case byte:
					final name = if (byte == " ".code) {
						"a space";
					} else if (byte < 0x20 || byte == 0x7f) {
						'the control character U+${byte.hex(4)}';
					} else {
						String.fromCharCode(byte);
					}
					// The rule refuses some percent-encoded bytes too (%0A, %0D).
					final encoded = "%" + byte.hex(2);
					final ends = around.match(url.substr(at)) && around.matchedRight() == "";
					final fix = at == 0 || ends || refused.match("/" + encoded) ? "remove it" : 'write it as $encoded';
					'contains $name $position, which the URL rule refuses; $fix';
			}
		}
		return wrongStart;
	}

	/**
		`value` as it would be written in a Haxe string literal between
		double quotes: `"` and `\` escaped, and a control character, a
		Unicode line break, or an invisible or text-direction formatting
		character (U+200B to U+200F, U+202A to U+202E, U+2066 to U+2069,
		U+FEFF) as `\xNN` or `\u{NNNN}`. So a message that quotes a refused
		literal stays on one line, and shows what the literal holds.
	**/
	public static function printable(value:String):String {
		return ~/[\x00-\x1f\x7f"\\\x{85}\x{200b}-\x{200f}\x{2028}-\x{202e}\x{2066}-\x{2069}\x{feff}]/g.map(value,
			special -> switch special.matched(0).fastCodeAt(0) {
				case '"'.code: '\\"';
				case '\\'.code: '\\\\';
				case code if (code < 0x80): "\\x" + code.hex(2);
				case code: "\\u{" + code.hex(4) + "}";
			});
	}
	#end
}
