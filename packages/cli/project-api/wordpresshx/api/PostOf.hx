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
		private post to anyone else. In a callback that WordPress runs while
		it makes this URL, such as one of `CoreHooks.postTypeLink`, it is `""`.
		A post type with `hiddenFromVisitors`
		has no pages, and reading the `link` of its posts is the error
		`WPHX7932`.
	**/
	final link:String;

	/**
		The date, for a scheduled post the one when WordPress publishes it. A
		draft that nobody gave a date has none: `date.isSet()` is false.
		`date: post.date` in a write leaves the date as it is.
	**/
	final date:PostDate;

	/** The ID of the author; 0 for a post without one. `with: [Author]` gives the name. */
	final authorId:Int;

	/** The ID of the post above this one; 0 for none. Only a post type with `hierarchical: true` has one. The user may not be allowed to read that post. */
	final parentId:Int;

	/** The order that a page or a hierarchical post type sets in its attributes; 0 when nobody set one. */
	final menuOrder:Int;

	/** When the post was last saved. */
	final modified:PostDate;

	/** The post meta values, an instance of the post type class. */
	final meta:T;
}
