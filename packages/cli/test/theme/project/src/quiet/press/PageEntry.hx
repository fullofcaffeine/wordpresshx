package quiet.press;

import wordpress.hx.hxx.PostContent;
import wordpress.hx.hxx.TemplateTagHtml;

/** A page as `page.php` shows it. */
typedef PageEntry = {
	final title:String;
	final content:PostContent;
	final postClass:String;
	final pageLinks:TemplateTagHtml;
}
