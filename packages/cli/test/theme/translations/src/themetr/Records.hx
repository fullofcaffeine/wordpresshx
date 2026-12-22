package themetr;

import wordpress.hx.hxx.PostContent;
import wordpress.hx.hxx.TemplateTagHtml;
import wordpress.hx.output.ValidatedUrl;

/** A post as a list template reads it. */
typedef Summary = {
	final id:Int;
	final title:String;
	final link:ValidatedUrl;
	final date:String;
}

/** A search template's record of the request. */
typedef Searched = {
	final searchQuery:String;
	final pagination:TemplateTagHtml;
}

/** A post as a post template reads it. */
typedef Entry = {
	final title:String;
	final link:ValidatedUrl;
	final date:String;
	final content:PostContent;
}

/** The site as the footer reads it. */
typedef Colophon = {
	final name:String;
}
