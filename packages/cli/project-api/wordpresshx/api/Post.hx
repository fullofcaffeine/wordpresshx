package wordpresshx.api;

/**
	A post, as `Posts` reads it from WordPress.

	`title` is the raw stored title (`post_title`). It has not passed through
	the `the_title` filters, so no plugin's title filter, this plugin's own
	included, changes it, and a `the_title` filter that reads posts cannot
	call itself again.

	The title is untrusted text that may contain tags and entities.
	WordPress treats it as HTML: it filters it with KSES when a user without
	the `unfiltered_html` capability saves it, and themes print the output of
	`the_title` without escaping. Code that returns a title from a
	String-returning filter such as `the_title` therefore hands WordPress
	HTML. A REST route sends it as JSON text, which a browser must escape
	before it shows it. A markup function that takes a loader's posts
	(`load:`) gets it as String, and server HXX escapes it for its position.
**/
typedef Post = {
	/** The post's id, from 1 to 2147483647, Haxe's largest `Int`. */
	final id:Int;

	/** The post type. `Posts` returns only the types `PostType` lists. */
	final type:PostType;

	/** The status. `Posts` returns only the statuses `PostStatus` lists. */
	final status:PostStatus;

	/** The raw stored title; `""` when WordPress holds something other than text there. */
	final title:String;

	/** The slug (`post_name`); `""` when WordPress holds something other than text there. */
	final slug:String;

	/**
		The post's URL, as `get_permalink` gives it; `""` when WordPress gives
		none, and before the action `setup_theme`, when it cannot make one
		yet. A draft, a pending and a scheduled post give the plain `?p=12`
		(`?page_id=12` for a page),
		which opens only for a user who may read the post, and so does a
		private post to anyone else. In a callback that WordPress runs while
		it makes this URL, such as one of `CoreHooks.postLink`, it is `""`.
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

	/** The ID of the post above this one; 0 for none. Only a page has one. The user may not be allowed to read that post. */
	final parentId:Int;

	/** The order that a page or a hierarchical post type sets in its attributes; 0 when nobody set one. */
	final menuOrder:Int;

	/** When the post was last saved. */
	final modified:PostDate;
}
