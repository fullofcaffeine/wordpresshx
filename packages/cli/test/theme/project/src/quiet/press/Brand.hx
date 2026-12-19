package quiet.press;

import wordpress.hx.output.ValidatedUrl;

/** The site, as the header shows it. */
typedef Brand = {
	final name:String;
	final description:String;
	final homeUrl:ValidatedUrl;
}
