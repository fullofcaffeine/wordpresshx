package quiet.press;

import wordpress.hx.hxx.TemplateTagHtml;
import wordpress.hx.output.ValidatedUrl;

/** The site, as the 404 page points back to it: the front page, and the footer menu's links. */
typedef Signpost = {
	final name:String;
	final homeUrl:ValidatedUrl;
	final footerMenu:TemplateTagHtml;
}
