package quiet.press;

import wordpress.hx.output.ValidatedUrl;

/** A post as `index.php` lists it; without `content`, the template never runs the `the_content` filters. */
typedef Summary = {
	final id:Int;
	final title:String;
	final link:ValidatedUrl;
	final date:String;
}
