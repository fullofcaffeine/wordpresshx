package wordpresshx.api;

/**
	What `with: [Author]` adds to a post. Write `Post & WithAuthor`, or
	`PostOf<Task> & WithAuthor`, for a parameter that takes such a post.
**/
typedef WithAuthor = {
	/** The author; null for a post without one, and for a user who was deleted. */
	final author:Null<PostAuthor>;
}
