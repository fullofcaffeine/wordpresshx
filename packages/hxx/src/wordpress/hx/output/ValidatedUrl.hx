package wordpress.hx.output;

/**
	A URL admitted for an HTML URL position such as `href` or `src`.

	Server HXX accepts a dynamic URL attribute value only of this type, and
	still escapes it with WordPress `esc_url` at the final sink (ADR-012).
	`Url.literal` creates one from a URL literal it checks at compile time.
	There is no constructor and no conversion from `String`. A run-time
	validator for URLs that are only known at run time is future work.
**/
abstract ValidatedUrl(String) {}
