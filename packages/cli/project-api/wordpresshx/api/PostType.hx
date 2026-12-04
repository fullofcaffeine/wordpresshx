package wordpresshx.api;

/** A WordPress post type that `Posts` can read. */
enum abstract PostType(String) to String {
	/** Blog posts. */
	final Post = "post";

	/** Pages. */
	final Page = "page";
}
