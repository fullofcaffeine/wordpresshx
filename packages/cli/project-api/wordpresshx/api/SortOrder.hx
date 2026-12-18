package wordpresshx.api;

/** The direction of `Posts.list`'s order, as WP_Query's `order` names it. */
enum abstract SortOrder(String) {
	/** Smallest, earliest or first in the alphabet first. */
	final Asc = "ASC";

	/** Largest, latest or last in the alphabet first: WordPress's default. */
	final Desc = "DESC";

	/** The name WP_Query's `order` takes, `"ASC"` or `"DESC"`. */
	public inline function toString():String {
		return this;
	}
}
