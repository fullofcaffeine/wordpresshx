package wordpresshx.api;

/**
	A core WordPress post status.

	Only `Publish` is public, and not for a post type with
	`hiddenFromVisitors`. `Posts` returns a post with another status
	only to a user who may read it, by WordPress's `read_post` check.
**/
enum abstract PostStatus(String) {
	/** Published: everyone can read it. */
	final Publish = "publish";

	/** Scheduled for a later date. */
	final Future = "future";

	/** A draft. */
	final Draft = "draft";

	/** Waiting for review. */
	final Pending = "pending";

	/** Private: only users who can read private posts see it. */
	final Private = "private";

	/**
		The WordPress name of the status, such as `"publish"`. There is no implicit
		conversion to `String`, so comparing with a misspelt name such as
		`"publised"` is a compile error; compare with the values above.
	**/
	public inline function toString():String {
		return this;
	}
}
