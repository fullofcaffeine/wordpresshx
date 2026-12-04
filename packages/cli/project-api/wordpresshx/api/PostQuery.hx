package wordpresshx.api;

/** What `Posts.query` reads. Every field is optional. */
typedef PostQuery = {
	/** The post type; `PostType.Post` when left out. */
	final ?type:PostType;

	/** The status; `PostStatus.Publish` when left out. */
	final ?status:PostStatus;

	/**
		The most posts to return, from 1 to `Posts.MAX_LIMIT` (100);
		`Posts.DEFAULT_LIMIT` (10) when left out. A smaller value reads 1 post
		and a larger one 100.
	**/
	final ?limit:Int;
}
