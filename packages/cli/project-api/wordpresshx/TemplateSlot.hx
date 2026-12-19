package wordpresshx;

/**
	A place in WordPress's template hierarchy that a theme template fills.
	Write the constructor in a `Templates.of` call, such as
	`Templates.of(Single, Article.render)`; it needs no import there. Each
	constructor names exactly one file of the theme, so a misspelt template
	file name, which WordPress would silently ignore, is a compile error
	instead.

	WordPress itself picks the template for each request, by its hierarchy:
	the theme only provides the files. A request that a more specific slot
	fits, such as a page, uses that slot's template when the theme has one,
	and `index.php` otherwise. This type has its own module, so that
	importing `wordpresshx.WordPress` does not bring the names `Index`,
	`Single` and the others into every module that declares a theme.

	A template of a list of posts (`Index`, `Archive`, `FrontPage`, `Search`)
	takes the Loop's posts, `posts:Array<Entry>`, and may take a second
	record of the request's values, such as `pagination`. A template of one
	post (`Single`, `Page`) takes the current post, `post:Entry`, whose
	record may also read the post's page links and comments. `NotFound`
	takes the site, `site:SiteInfo`, as the header and the footer do.
**/
enum TemplateSlot {
	/**
		`index.php`: the template WordPress falls back to when no other
		template of the theme fits the request. With a static front page, it
		also lists the posts on the page of posts (`home.php`, which this API
		has no slot for, comes before it). Every theme needs one. It takes
		the Loop's posts, and may take a record of the request with
		`pagination`.
	**/
	Index;

	/**
		`single.php`: a single post, of any post type but pages (which have
		`Page`) that has no `single-<type>.php`; an attachment tries
		`attachment.php` first. It takes the current post, `post:Entry`, once
		for each post of the Loop, or the Loop's posts.
	**/
	Single;

	/**
		`page.php`: a page that has no page template of its own
		(`page-<slug>.php`, `page-<id>.php`). It takes the current page,
		`post:Entry`, or the Loop's posts.
	**/
	Page;

	/**
		`archive.php`: a category, tag, custom taxonomy, author, date or post
		type archive without a more specific template, such as
		`category.php`. It takes
		the Loop's posts, and may take a record of the request with
		`pagination` and `archiveTitle`.
	**/
	Archive;

	/**
		`front-page.php`: the site's front page. Whether it lists the latest
		posts or shows one static page depends on the site's `show_on_front`
		setting, so it takes the Loop's posts: with a static front page,
		the list holds that page. It may take a record of the request with
		`pagination`.

		Leave out `FrontPage` unless the front page has its own design.
		Without it, WordPress uses `Page` for a static front page and `Index`
		for the latest posts.
	**/
	FrontPage;

	/**
		`search.php`: the results of a search. It takes the Loop's posts,
		the matches, and may take a record of the request with `pagination`
		and `searchQuery`.
	**/
	Search;

	/**
		`404.php`: a request that found nothing; WordPress answers it with
		status 404. It takes the site, `site:SiteInfo`.
	**/
	NotFound;
}
