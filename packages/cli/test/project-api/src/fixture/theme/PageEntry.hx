package fixture.theme;

import wordpress.hx.hxx.PostContent;
import wordpress.hx.hxx.TemplateTagHtml;

/** A page as `page.php` shows it: no comments. */
typedef PageEntry = {
	final title:String;
	final content:PostContent;
	final pageLinks:TemplateTagHtml;
}
