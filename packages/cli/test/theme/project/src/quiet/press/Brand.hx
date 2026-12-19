package quiet.press;

import wordpress.hx.hxx.TemplateTagHtml;
import wordpress.hx.output.ValidatedUrl;

/** The site, as the header shows it: its logo, its name and tagline, and the primary menu. */
typedef Brand = {
	final name:String;
	final description:String;
	final homeUrl:ValidatedUrl;
	final customLogo:TemplateTagHtml;
	final primary:TemplateTagHtml;
}
