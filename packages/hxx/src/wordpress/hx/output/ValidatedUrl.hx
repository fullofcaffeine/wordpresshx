package wordpress.hx.output;

/**
	A URL admitted for an HTML URL position such as `href` or `src`.

	Server HXX accepts a dynamic URL attribute value only of this type, and
	still escapes it with WordPress `esc_url` at the final sink (ADR-012).
	`Url.literal` creates one from a URL literal it checks at compile time.
	There is no constructor and no conversion from `String`.

	One other producer exists, in generated PHP rather than Haxe: the template
	reader of a theme declared with `WordPress.theme` gives a template record's
	`link` (`get_permalink()`) and `homeUrl` (`home_url( '/' )`) fields as this
	type. It checks each URL at run time with the rule of `Url.literal`, and
	gives `""` for any URL that fails it, such as a `javascript:` or a
	protocol-relative `//host` URL from a filter (ADR-012, amendment of
	2026-12-18). A run-time validator that Haxe code can call is future work.
**/
abstract ValidatedUrl(String) {}
