package wordpresshx.cli.project;

/**
	The run-time form of `Url.literal`'s rule, as PHP for a generated class
	that gives server HXX a URL that WordPress made as a `ValidatedUrl`
	(ADR-012, amendment of 2026-12-18). A theme's template reader uses it for
	a post's permalink and the home URL.

	The method keeps a URL only when it starts with `https://` or `http://`
	(in any letter case), a single `/` (not `//`) or `#`, and holds no ASCII
	space or control character (U+0000 to U+0020, U+007F) and no backslash.
	It gives `""` for any other value, `false` included. `esc_url` still runs
	where the markup writes the URL.

	`scripts/scaffold/test-theme-url-rule.py` runs this method, as the theme
	golden `includes/TemplateLocals.php` holds it, in PHP, and
	`Url.literalRejection` in Haxe, over the same URLs, and requires the
	verdicts written there.
**/
class RuntimeUrlCheck {
	/**
		The PHP source of the private static method `name( $value ): string`
		with its doc comment, each line starting with `indent`: the indent of
		a member in the generated class body.
	**/
	public static function method(name:String, indent:String):String {
		return indent
			+ "/**\n"
			+ indent
			+ " * A URL that WordPress made, kept for a link only when it starts with https://, http://,\n"
			+ indent
			+ " * a single / or #, and holds no ASCII space or control character and no backslash: the rule of\n"
			+ indent
			+ " * Url.literal. Anything else, such as a javascript: URL or a protocol-relative //host URL\n"
			+ indent
			+ " * from a filter, is the empty string. esc_url() still runs where the markup writes it.\n"
			+ indent
			+ " *\n"
			+ indent
			+ " * @param string|false $value The URL, or false when WordPress has none.\n"
			+ indent
			+ " */\n"
			+ indent
			+ "private static function "
			+ name
			+ "( $value ): string {\n"
			+ indent
			+ "\tif ( ! is_string( $value ) || 1 === preg_match( '/[\\x00-\\x20\\x7f\\\\\\\\]/', $value ) ) {\n"
			+ indent
			+ "\t\treturn '';\n"
			+ indent
			+ "\t}\n"
			+ indent
			+ "\treturn 1 === preg_match( '#^(?:https?://|/(?!/)|\\#)#i', $value ) ? $value : '';\n"
			+ indent
			+ "}\n";
	}
}
