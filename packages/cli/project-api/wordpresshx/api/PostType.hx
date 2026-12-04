package wordpresshx.api;

/** A WordPress post type that `Posts` can read. */
enum abstract PostType(String) {
	/** Blog posts. */
	final Post = "post";

	/** Pages. */
	final Page = "page";

	/**
		The WordPress name of the post type, such as `"post"`. There is no implicit
		conversion to `String`, so comparing with a misspelt name such as
		`"pots"` is a compile error; compare with the values above.
	**/
	public inline function toString():String {
		return this;
	}
}
