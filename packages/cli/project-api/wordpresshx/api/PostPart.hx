package wordpresshx.api;

/**
	What a read of `Posts` can add to each post: `with: [Author, FeaturedImage(Medium)]`.
	Each costs queries or work, so a read gives only what its call lists.
**/
enum PostPart {
	/** `author`: the author's ID and name (`WithAuthor`). */
	Author;

	/** `renderedExcerpt`: the excerpt as a theme prints it (`WithRenderedExcerpt`). */
	RenderedExcerpt;

	/** `featuredImage`: the featured image in this size (`WithFeaturedImage`). */
	FeaturedImage(size:ImageSize);
}
