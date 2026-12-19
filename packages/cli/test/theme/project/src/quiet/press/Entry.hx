package quiet.press;

import wordpress.hx.hxx.PostContent;
import wordpress.hx.hxx.TemplateTagHtml;
import wordpress.hx.output.ValidatedUrl;

/** A post as `single.php` shows it, with its featured image: each field is a value the template reads from WordPress's Loop. */
typedef Entry = {
	final title:String;
	final link:ValidatedUrl;
	final date:String;
	final content:PostContent;
	final postClass:String;
	final thumbnail:TemplateTagHtml;
	final pageLinks:TemplateTagHtml;
	final comments:TemplateTagHtml;
}
