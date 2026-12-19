package quiet.press;

import wordpress.hx.output.ValidatedUrl;

/** The site, as the 404 page points back to it. */
typedef Signpost = {
	final name:String;
	final homeUrl:ValidatedUrl;
}
