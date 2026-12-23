package wordpresshx.api;

/**
	A post of one of the plugin's post types, as `Posts.find` and
	`Posts.list` read it: `PostOf<Task>` for the post type class `Task`.

	`meta` is an instance of the post type class, one field for each post
	meta value, read with the rules that `PostTypes.of` documents for
	values stored by other code: a value of the field's type, or the field's
	default when the post has no stored value or one of another type.

	`title` is the raw stored title, as for `Post`: untrusted text that may
	hold tags and entities.

	A post type class is not a REST answer or a loader result yet: a route
	or a loader copies the fields it needs into a record of its own.
**/
typedef PostOf<T> = {
	/** The post's id, from 1 to 2147483647. */
	final id:Int;

	/** The status, one of those that `PostStatus` lists. */
	final status:PostStatus;

	/** The raw stored title; `""` when WordPress holds something other than text there. */
	final title:String;

	/** The slug (`post_name`); `""` when WordPress holds something other than text there. */
	final slug:String;

	/**
		The post's URL, as `get_permalink` gives it (the `post_type_link`
		filter included); `""` when WordPress gives none. A draft, a pending
		and a scheduled post give the plain `?post_type=task_board_task&p=12`,
		which opens only for a user who may read the post, and so does a
		private post to anyone else.
	**/
	final link:String;

	/**
		The publication date in UTC, as the core REST API's `date_gmt`
		writes it: `2026-12-18T09:30:00`. A draft that has no date of its own
		yet gives its local date converted to UTC, as core REST does. `""`
		when WordPress holds no date.
	**/
	final dateGmt:String;

	/** The post meta values, an instance of the post type class. */
	final meta:T;
}
