package wordpress.hx.output;

/**
	A URL admitted for an HTML URL position such as `href` or `src`.

	Server HXX accepts a dynamic URL attribute value only of this type, and
	still escapes it with WordPress `esc_url` at the final sink (ADR-012).
	`Url.literal` creates one from a URL literal it checks at compile time,
	with the rule below. There is no constructor and no conversion from
	`String`.

	The SDK makes one more kind at run time, in generated PHP, from a URL
	that WordPress makes and that a filter can change. `SettingsPage.url`,
	`PostTypes.listUrl` and `PostTypes.newUrl` give the URL of one admin
	screen of the plugin from WordPress's `admin_url()`. The template reader
	of a theme declared with `WordPress.theme` gives a template record's
	`link` (`get_permalink()`) and `homeUrl` (`home_url( '/' )`) fields. Both
	check the URL with the rule of `Url.literal`, which `esc_url` and the
	browser cannot turn into another kind of link: a URL that fails it, such
	as a `javascript:` or `//host` URL from a filter, becomes `""`
	(`wordpress.hx.output._internal.UrlRule`; ADR-012, amendments of
	2026-12-18 and 2026-12-21). A run-time validator that application code
	can call on any `String` is future work.
**/
abstract ValidatedUrl(String) {}
