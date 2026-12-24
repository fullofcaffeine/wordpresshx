package wordpresshx.api;

/**
	What `Posts.list` sorts by, as WP_Query's `orderby` names it. Posts with
	the same value keep the order of their ids in the same direction, so a
	page never repeats or skips a post that another page shows.
**/
enum abstract PostOrderBy(String) {
	/** The publication date (`post_date`), the site's local time. */
	final Date = "date";

	/** The date of the last save (`post_modified`), the site's local time. */
	final Modified = "modified";

	/** The raw stored title, in the database's collation order. */
	final Title = "title";

	/** The menu order (`menu_order`) that a page or a hierarchical post type sets in its attributes. */
	final MenuOrder = "menu_order";

	/** The name WP_Query's `orderby` takes, such as `"menu_order"`. */
	public inline function toString():String {
		return this;
	}
}
