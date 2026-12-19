package quiet.press;

import wordpress.hx.hxx.TemplateTagHtml;

/** The request's values that search results show besides the matches. */
typedef SearchInfo = {
	final searchQuery:String;
	final pagination:TemplateTagHtml;
}
