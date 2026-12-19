package fixture.theme;

import wordpress.hx.hxx.TemplateTagHtml;

/** A post record that reads the request's pagination by mistake. */
typedef Paginated = {
	final title:String;
	final pagination:TemplateTagHtml;
}
