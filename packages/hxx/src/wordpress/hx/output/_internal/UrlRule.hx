package wordpress.hx.output._internal;

/**
	The one rule of `ValidatedUrl` (ADR-012, amendments of 2026-12-18,
	2026-12-21 and 2026-12-24), for a URL known only at run time and for a URL literal.
	`CheckedUrl.of` writes `PATTERN` into markup's PHP, for a URL that only
	WordPress knows, such as what `admin_url()` returns after its filters.
	The CLI writes it into a theme's template reader, for `get_permalink()`
	and `home_url()`. `Url.literal` and a literal URL attribute of server HXX
	apply the same pattern at compile time (`Url.literalRejection`).

	It is a plain class, without `#if macro`, so that the CLI, a JavaScript
	program, can read it too. Only macro code refers to it in a compile of
	PHP, so that compile has no class for it.
**/
class UrlRule {
	/** The most bytes that an admitted URL has, with the white space around it. Common web servers refuse a longer request line. **/
	public static inline final MAX_BYTES = 8192;

	/** White space that may stand around a URL and that the rule takes away, for `PATTERN`'s flags. A browser takes it away too. **/
	public static inline final AROUND = "[ \\t\\r\\n]";

	/** The schemes of a link that opens a mail, phone or message program, not a page. **/
	public static inline final CONTACT = "(?:mailto|tel|sms):";

	/** The start of an `http(s)` URL without a space in its host, which no browser can open. **/
	public static inline final WEB = "https?://(?![^/?#]* [^ \\t\\r\\n])";

	/** The relative links for which WordPress can mistake the text before a colon for a scheme. **/
	public static inline final RELATIVE = "(?:[?#]|[a-z0-9-]+\\.php(?=[/?#]|" + AROUND + "*+\\z))";

	/**
		How an admitted URL starts, for `PATTERN`'s flags (`i`, `s`). The
		name of a PHP file is the one that `esc_url` takes as a relative URL:
		it writes `http://` before every other one, such as `recipes/`.
	**/
	public static inline final START = "(?:" + WEB + "|/(?!/)|" + RELATIVE + "(?=[^:]*(?:/\\?|\\z))|" + CONTACT + ")";

	/**
		One byte of an admitted URL, for `PATTERN`'s flags: a byte that
		WordPress's `esc_url` keeps, but not the `%` of `%0a` or `%0d` and
		not the `&` of `&#` or `&amp;#`. Or the spaces between two other
		bytes, which `esc_url` writes as `%20`.
	**/
	public static inline final UNIT = "(?:[-a-z0-9\\x7e+_.?#=!;,/:@$|*'()\\[\\]\\x80-\\xff]|&(?!#|amp;#)|%(?!0[ad])| ++(?![\\t\\r\\n]|\\z))";

	/**
		The rule as one PCRE pattern for PHP's `preg_replace` with an
		empty replacement. It matches the whole of a URL that the rule
		refuses, so `preg_replace` gives `""` for it. In a URL that the rule
		admits, it matches only the white space before and after it, so
		`preg_replace` gives exactly the text that the rule checked.

		The rule admits a URL that, without the spaces, tabs and line breaks
		around it:

		- starts with `https://` or `http://` (`i`: in any letter case), a
		  single `/` (not `//`), `?`, `#`, `mailto:`, `tel:` or `sms:`, or is
		  a PHP file such as `index.php`, alone or before `/`, `?` or `#`;
		- in a query, fragment or relative PHP link, the part before the first
		  colon must contain /? or there must be no colon. Otherwise esc_url
		  treats the start as a scheme and returns an empty link.
		- holds only the bytes that WordPress's `esc_url` keeps
		  (`a-z`, `A-Z`, `0-9` and `-~+_.?#=!&;,/:%@$|*'()[]`, and every byte
		  from 0x80), so `esc_url` deletes nothing: a deleted `"` would turn
		  `/"/host` into `//host`. A tab, a line break or another control
		  character, a backslash, `"`, `<`, `>`, `{`, `}`, `^` and a backquote
		  are refused. So are `{` and `}`, although a browser would encode
		  them, because `esc_url` deletes them;
		- or a space, which `esc_url` writes as `%20`, as a browser does, but
		  not in the host of an `http(s)` URL;
		- holds no `%0a` or `%0d` in any letter case, which `esc_url` deletes
		  (it keeps them in a `mailto:` URL, where the rule refuses them too);
		- holds no `&#`: a browser decodes a numeric character reference in
		  the attribute, so `/&#47;host` or `/&#9;/host` would reach the URL
		  parser as `//host`;
		- holds no `&amp;#` (in any letter case): `esc_url` of WordPress 6.8
		  and earlier writes `/&amp;#47;host` as `/&#047;host`, which a
		  browser reads as `//host` (WordPress 6.9 writes `&#038;#47;`);
		- is at most `MAX_BYTES` (8,192) bytes long, with what is around it.

		A `mailto:`, `tel:` or `sms:` URL is for the `href` of an `<a>`. The
		markup writes `""` for it in `src`, `action` and `formaction`
		(`CONTACT_PATTERN`).

		`esc_url` can still change an admitted URL, but not into a link to
		another site or another scheme. It writes `&` as `&#038;` and `'` as
		`&#039;`, which a browser reads back, can write `[`, `]` as `%5B`,
		`%5D`, and writes a scheme such as `HTTP://` in lower case. It writes `;//`
		as `://`, so `/;//host` becomes the path `/://host` and `#a;//b`
		can still give an empty link. A named reference, such as
		`&quot;`, stays one, and a browser decodes it to its character; a
		name that is not in WordPress's list of entity names, such as
		`&sol;`, is written as text (`&#038;sol;`). That list is the global
		`$allowedentitynames`: a plugin that adds `sol` to it would make
		`/&sol;host` reach the browser as `//host`, as a `clean_url` filter
		can return any URL.
		The length bound, the possessive repetitions and the look-behind keep
		the match within PCRE's limits, and its time linear; without the `u`
		flag PCRE reads bytes, so a URL that is not valid UTF-8 does not make
		`preg_replace` fail either.
	**/
	public static inline final PATTERN = "~^(?!(?=.{0," + MAX_BYTES + "}\\z)" + AROUND + "*+" + START + UNIT + "*+" + AROUND + "*+\\z).*\\z|^" + AROUND
		+ "++|(?<!" + AROUND + ")" + AROUND + "++\\z~is";

	/**
		The whole of an admitted `mailto:`, `tel:` or `sms:` URL, for
		`preg_replace` where markup writes a URL that a browser loads or
		sends a form to.
	**/
	public static inline final CONTACT_PATTERN = "~^" + CONTACT + ".*\\z~is";
}
