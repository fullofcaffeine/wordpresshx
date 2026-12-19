package quiet.press;

import wordpress.hx.output.ValidatedUrl;

/** A post as a list shows it; without `content`, a list never runs the `the_content` filters. */
typedef Summary = {
	final id:Int;
	final title:String;
	final link:ValidatedUrl;
	final date:String;
	final postClass:String;
}
