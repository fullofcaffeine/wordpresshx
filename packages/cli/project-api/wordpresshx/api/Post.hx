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
		private post to anyone else.
	**/
	final link:String;

	/**
		The date in UTC, as the core REST API's `date_gmt` writes it:
		`2026-12-18T09:30:00`; for a scheduled post, the date when WordPress
		publishes it. A draft that has no date of its own yet gives its local
		date converted to UTC, as core REST does. `""` when WordPress holds no
		date. `PostDate.gmt(post.dateGmt)` is the same date in a write.
	**/
	final dateGmt:String;
}
