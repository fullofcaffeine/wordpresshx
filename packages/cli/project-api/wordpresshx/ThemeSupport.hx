package wordpresshx;

/**
	A feature of WordPress that a theme turns on with `add_theme_support`,
	listed in the `supports` of `WordPress.theme`, such as
	`supports: [CustomLogo, PostThumbnails]`; the constructors need no import
	there. The generated `functions.php` adds each on `after_setup_theme`.

	wphx always adds `title-tag`, `automatic-feed-links` and `html5` (for
	core's comment form and list, search form, gallery, caption and
	navigation widgets): every theme needs them. A field that
	reads a value of a support, such as `customLogo`, is a compile error
	without it (`WPHX8019`).
**/
enum ThemeSupport {
	/** `custom-logo`: Appearance > Customize sets a logo, which a record of the site reads as `customLogo` (`get_custom_logo()`). */
	CustomLogo;

	/** `post-thumbnails`: posts have a featured image, which a post record reads as `thumbnail` (`get_the_post_thumbnail()`). */
	PostThumbnails;

	/**
		`wp-block-styles`: WordPress loads the block library's opinionated
		styles (`wp-block-library-theme`), such as the quote block's border,
		on the front end and in the editor, besides `wp-block-library`, which
		it always loads. (Not the styles of a block's `styles`, which a plugin
		declares.)
	**/
	OpinionatedBlockStyles;

	/** `responsive-embeds`: embedded videos keep their aspect ratio as the page narrows. */
	ResponsiveEmbeds;
}
