package fixture.theme;

import wordpress.hx.hxx.PostContent;
import wordpress.hx.output.ValidatedUrl;

/** Every post value a template can read, declared out of name order. */
typedef Entry = {
	final title:String;
	final link:ValidatedUrl;
	final id:Int;
	final date:String;
	final content:PostContent;
}
