package wordpress.hx.output._internal;

/**
	The one rule of `ValidatedUrl` (ADR-012, amendments of 2026-12-18 and
	2026-12-21), for a URL known only at run time and for a URL literal.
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
	/** The most bytes that an admitted URL has. **/
	public static inline final MAX_BYTES = 4096;

	/** How an admitted URL starts, for `PATTERN`'s flags (`i`, `s`). **/
	public static inline final START = "(?:https?://|/(?!/)|#)";

	/**
		One byte of an admitted URL, for `PATTERN`'s flags: a byte that
		WordPress's `esc_url` keeps, but not the `%` of `%0a` or `%0d` and
		not the `&` of `&#` or `&amp;#`.
	**/
	public static inline final UNIT = "(?:[-a-z0-9\\x7e+_.?#=!;,/:@$|*'()\\[\\]\\x80-\\xff]|&(?!#|amp;#)|%(?!0[ad]))";

	/**
		The rule as one PCRE pattern for PHP's `preg_replace` with an
		empty replacement. It matches the whole of a URL that the rule
		refuses, so `preg_replace` gives `""` for it, and nothing in a URL that
		the rule admits, which `preg_replace` gives back as it is.

		The rule admits a URL that:

		- starts with `https://` or `http://` (`i`: in any letter case), a
		  single `/` (not `//`), or `#`;
		- holds only the bytes that WordPress's `esc_url` keeps
		  (`a-z`, `A-Z`, `0-9` and `-~+_.?#=!&;,/:%@$|*'()[]`, and every byte
		  from 0x80), so `esc_url` deletes nothing: a deleted `"` would turn
		  `/"/host` into `//host`. A space, a control character, a backslash,
		  `"`, `<`, `>`, `{`, `}`, `^` and a backquote are refused;
		- holds no `%0a` or `%0d` in any letter case, which `esc_url` deletes;
		- holds no `&#`: a browser decodes a numeric character reference in
		  the attribute, so `/&#47;host` or `/&#9;/host` would reach the URL
		  parser as `//host`;
		- holds no `&amp;#` (in any letter case): `esc_url` of WordPress 6.8
		  and earlier writes `/&amp;#47;host` as `/&#047;host`, which a
		  browser reads as `//host` (WordPress 6.9 writes `&#038;#47;`);
		- is at most `MAX_BYTES` (4,096) bytes long.

		`esc_url` can still change an admitted URL, but not into a link to
		another site or another scheme. It writes `&` as `&#038;` and `'` as
		`&#039;`, which a browser reads back, can write `[`, `]` as `%5B`,
		`%5D`, and writes a scheme such as `HTTP://` in lower case. It gives `""` for a `#` URL with a `:`, such as
		`#a:b`, whose start it reads as a scheme (unless `/?` comes before
		the `:`). It writes `;//` as `://`,
		so `/;//host` becomes the path `/://host`. A named reference, such as
		`&quot;`, stays one, and a browser decodes it to its character; a
		name that is not in WordPress's list of entity names, such as
		`&sol;`, is written as text (`&#038;sol;`). That list is the global
		`$allowedentitynames`: a plugin that adds `sol` to it would make
		`/&sol;host` reach the browser as `//host`, as a `clean_url` filter
		can return any URL.
		The length bound and the possessive repetition keep the match within
		PCRE's limits; without the `u` flag PCRE reads bytes, so a URL that is
		not valid UTF-8 does not make `preg_replace` fail either.
	**/
	public static inline final PATTERN = "~^(?!(?=.{0," + MAX_BYTES + "}\\z)" + START + UNIT + "*+\\z).*\\z~is";
}
