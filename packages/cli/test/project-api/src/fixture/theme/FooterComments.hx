package fixture.theme;

import wordpress.hx.hxx.TemplateTagHtml;

/** A footer record that reads a post's comments by mistake. */
typedef FooterComments = {
	final name:String;
	final comments:TemplateTagHtml;
}
