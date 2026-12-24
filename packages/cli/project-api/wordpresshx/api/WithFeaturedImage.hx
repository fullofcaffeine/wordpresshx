package wordpresshx.api;

/**
	What `with: [FeaturedImage(size)]` adds to a post. Write
	`Post & WithFeaturedImage` for a parameter that takes such a post.
**/
typedef WithFeaturedImage = {
	/**
		The featured image; null for a post without one, and when WordPress has
		no image for its file. A PDF has one when WordPress made a preview of it.
	**/
	final featuredImage:Null<PostImage>;
}
