package wordpresshx.api;

/**
	What `with: [FeaturedImage(size)]` adds to a post. Write
	`Post & WithFeaturedImage` for a parameter that takes such a post.
**/
typedef WithFeaturedImage = {
	/** The featured image; null for a post without one, and when its file is not an image. */
	final featuredImage:Null<PostImage>;
}
