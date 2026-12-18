package wordpress.hx.output;

/**
	A URL admitted for an HTML URL position such as `href` or `src`.

	Server HXX accepts a dynamic URL attribute value only of this type, and
	still escapes it with WordPress `esc_url` at the final sink (ADR-012).
	`Url.literal` creates one from a URL literal it checks at compile time.
	There is no constructor and no conversion from `String`.

	The SDK makes one more kind at run time. `SettingsPage.url`,
	`PostTypes.listUrl` and `PostTypes.newUrl` give the URL of one admin
	screen of the plugin from WordPress's `admin_url()`, and the generated
	PHP checks that URL with a rule stricter than `Url.literal`'s, which
	`esc_url` and the browser cannot turn into another kind of link: a URL
	that fails it, such as a `javascript:` or `//host` URL from an
	`admin_url` filter, becomes `""` (`wordpress.hx.output._internal.CheckedUrl`;
	ADR-012, amendment of 2026-12-18). A run-time validator that application
	code can call on any `String` is future work.
**/
abstract ValidatedUrl(String) {}
