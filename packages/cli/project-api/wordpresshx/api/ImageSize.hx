package wordpresshx.api;

/**
	The size of an image of the media library: one of WordPress's own, whose
	pixels are in Settings > Media, or the name of one that the plugin or the
	theme registered with `add_image_size`, written as text:
	`FeaturedImage("recipe-card")`.

	WordPress gives the original image for a name that nobody registered, and
	for an image that was uploaded before the size was registered.
**/
enum abstract ImageSize(String) from String {
	/** `thumbnail`: cropped to a square, 150 pixels wide unless the site changed it. */
	final Thumbnail = "thumbnail";

	/** `medium`: at most 300 pixels wide and high unless the site changed it. */
	final Medium = "medium";

	/** `medium_large`: at most 768 pixels wide. */
	final MediumLarge = "medium_large";

	/** `large`: at most 1024 pixels wide and high unless the site changed it. */
	final Large = "large";

	/** `full`: the image as it was uploaded, or WordPress's scaled copy of a very large one. */
	final Full = "full";

	/** The name that WordPress knows the size by. */
	public inline function toString():String {
		return this;
	}
}
