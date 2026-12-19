package fixture.theme;

import wordpress.hx.hxx.PostContent;
import wordpress.hx.hxx.TemplateTagHtml;

/** A post with its featured image. */
typedef Featured = {
	final title:String;
	final thumbnail:TemplateTagHtml;
	final content:PostContent;
}
