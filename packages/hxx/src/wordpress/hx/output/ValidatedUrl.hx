package wordpress.hx.output;

/**
	A URL admitted for an HTML URL position such as `href` or `src`.

	Server HXX accepts a dynamic URL attribute value only of this type, and
	still escapes it with WordPress `esc_url` at the final sink (ADR-012).
	`Url.literal` creates one from a URL literal it checks at compile time,
	with the rule below. Markup has no constructor and no conversion from
	`String`.

	It may be a `mailto:`, `tel:` or `sms:` URL, which only the `href` of an
	`<a>` can use: `src`, `action` and `formaction` get `""` for it.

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
	2026-12-18, 2026-12-21 and 2026-12-24).

	The record that a plugin's loader gives to markup may hold one too, and
	the loader gives it a `String`, such as `link: post.link`. That code is
	outside the markup package, where the type proves nothing. The generated
	adapter checks each one with the same rule before markup gets it, and
	gives `""` for a URL that fails (ADR-012, amendment of 2026-12-23). So
	only the compiles of that code, which `wphx` runs with
	`wordpress-hx-markup-package`, have the conversion. The compile that
	writes markup's PHP has none.
**/
abstract ValidatedUrl(String) #if (wordpress_hx_markup_package && !reflaxe) from String #end {}
