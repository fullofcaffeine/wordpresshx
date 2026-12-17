package wordpresshx;

/**
	A feature of the post editor that a post type supports, as
	`register_post_type`'s `supports` names it. Write the constants in a
	post type's `supports`, such as `supports: [Title, Editor]`; they need no
	import there. This type has its own module, so that importing
	`wordpresshx.WordPress` does not bring names such as `Title` and `Editor`
	into every module that declares a plugin.
**/
enum abstract PostTypeSupport(String) to String {
	/** `title`: the post title. */
	final Title = "title";

	/** `editor`: the post content, in the block editor. */
	final Editor = "editor";

	/** `author`: the author, which an editor may change. */
	final Author = "author";

	/** `thumbnail`: the featured image, where the theme supports featured images. */
	final Thumbnail = "thumbnail";

	/** `excerpt`: the excerpt. */
	final Excerpt = "excerpt";

	/** `comments`: comments on the posts. */
	final Comments = "comments";

	/** `trackbacks`: trackbacks to the posts. */
	final Trackbacks = "trackbacks";

	/** `revisions`: stored revisions of each post. */
	final Revisions = "revisions";

	/** `page-attributes`: the menu order, and the parent of a post of a hierarchical type. */
	final PageAttributes = "page-attributes";

	/** `post-formats`: post formats, where the theme supports them. */
	final PostFormats = "post-formats";

	/**
		`custom-fields`: the post meta. A post type with meta gets it without
		listing it, because WordPress leaves the meta out of the type's REST
		API, and so out of the block editor, without it.
	**/
	final CustomFields = "custom-fields";
}
