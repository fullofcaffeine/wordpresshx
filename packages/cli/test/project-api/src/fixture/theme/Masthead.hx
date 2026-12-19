package fixture.theme;

import wordpress.hx.hxx.TemplateTagHtml;
import wordpress.hx.output.ValidatedUrl;

/** The site as a header with a logo and the primary menu shows it. */
typedef Masthead = {
	final name:String;
	final homeUrl:ValidatedUrl;
	final customLogo:TemplateTagHtml;
	final primary:TemplateTagHtml;
}
