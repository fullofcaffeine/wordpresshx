package wordpresshx;

/**
	A taxonomy of WordPress itself, on its posts, that `Posts` and `Terms`
	take beside the plugin's own taxonomies. Write `Category` or `Tag` there;
	they need no import. A taxonomy class of the plugin with one of these
	names comes first.
**/
enum abstract CoreTaxonomy(String) to String {
	/** `category`: the categories of the site's posts. */
	final Category = "category";

	/** `post_tag`: the tags of the site's posts. */
	final Tag = "post_tag";
}
