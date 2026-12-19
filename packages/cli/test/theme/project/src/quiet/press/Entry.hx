package quiet.press;

import wordpress.hx.hxx.PostContent;
import wordpress.hx.hxx.TemplateTagHtml;
import wordpress.hx.output.ValidatedUrl;

/** A post as `single.php` shows it: each field is a value the template reads from WordPress's Loop. */
typedef Entry = {
	final title:String;
	final link:ValidatedUrl;
	final date:String;
	final content:PostContent;
	final postClass:String;
	final pageLinks:TemplateTagHtml;
	final comments:TemplateTagHtml;
}
