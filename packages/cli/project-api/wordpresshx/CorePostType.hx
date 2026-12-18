package wordpresshx;

/**
	A post type of WordPress itself that a declaration may name beside the
	plugin's own post types: in a taxonomy's `postTypes`, in a sidebar's
	`postTypes`, and in `PostTypes.saved`. Write `Post` or `Page` there; they
	need no import. This type has its own module, so that importing
	`wordpresshx.WordPress` does not bring the names `Post` and `Page` into
	every module that declares a plugin.
**/
enum abstract CorePostType(String) to String {
	/** `post`: the site's posts. */
	final Post = "post";

	/** `page`: the site's pages. */
	final Page = "page";
}
