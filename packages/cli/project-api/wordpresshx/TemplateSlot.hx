package wordpresshx;

/**
	A place in WordPress's template hierarchy that a theme template fills.
	Write the constructor in a `Template.of` call, such as
	`Template.of(Single, Article.render)`; it needs no import there. Each
	constructor names exactly one file of the theme, so a misspelt template
	file name, which WordPress would silently ignore, is a compile error
	instead.

	WordPress itself picks the template for each request, by its hierarchy:
	the theme only provides the files. This type has its own module, so
	that importing `wordpresshx.WordPress` does not bring the names `Index`
	and `Single` into every module that declares a theme.
**/
enum TemplateSlot {
	/**
		`index.php`: the template WordPress falls back to when no other
		template of the theme fits the request, such as the home page of
		posts, an archive, a search, a page or a 404 without their own
		templates. Every theme needs one. Its render function takes the
		Loop's posts, `posts:Array<Entry>`.
	**/
	Index;

	/**
		`single.php`: a single post, of any post type that has no
		`single-<type>.php`. Its render function takes the current post,
		`post:Entry`, once for each post of the Loop, or the Loop's posts,
		`posts:Array<Entry>`.
	**/
	Single;
}
