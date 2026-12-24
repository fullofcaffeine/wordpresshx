package fixture.blocks;

import wordpress.hx.output.ValidatedUrl;

/** One post of the post shelf, with a link to it. */
typedef ShelfLink = {
	final title:String;
	final link:ValidatedUrl;
}
