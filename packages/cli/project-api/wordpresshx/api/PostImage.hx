package wordpresshx.api;

/**
	The featured image of a post in one size, as `with: [FeaturedImage(size)]`
	reads it.

	`html` is the simplest way to show it. For an `<img>` of your own, give
	`url` to a loader's record as a `ValidatedUrl`, with the other fields.
**/
typedef PostImage = {
	/** The ID of the image in the media library. */
	final id:Int;

	/** The URL of the image file in this size. */
	final url:String;

	/** The alternative text of the media library, plain text; `""` for an image without one. */
	final alt:String;

	/** The width in pixels; 0 when WordPress does not know it, such as for an SVG. */
	final width:Int;

	/** The height in pixels; 0 when WordPress does not know it. */
	final height:Int;

	/**
		The `<img>` that a theme prints with `the_post_thumbnail`, with the
		`srcset` and `sizes` from which a phone picks a small file, and the
		`loading` that WordPress chose. Give it to a loader's record, and
		markup prints `{recipe.image}`.
	**/
	final html:RenderedContent;
}
