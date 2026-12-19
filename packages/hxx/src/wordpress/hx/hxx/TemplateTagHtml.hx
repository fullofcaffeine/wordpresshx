package wordpress.hx.hxx;

/**
	HTML that one of WordPress's template tags rendered for a theme
	template: the posts' pagination (`get_the_posts_pagination()`), a
	post's page links (`wp_link_pages()`), a post's comments
	(`comments_template()`) and featured image (`get_the_post_thumbnail()`),
	an archive's title (`get_the_archive_title()`), a menu location's menu
	(`wp_nav_menu()`) and the site's custom logo (`get_custom_logo()`). A
	theme template reads it as a field of its record:

	```haxe
	typedef Listing = {
		final pagination:TemplateTagHtml;
	}

	public static function render(posts:Array<Summary>, listing:Listing):ServerMarkup {
		return <section><for {post in posts}><h2>{post.title}</h2></for>{listing.pagination}</section>;
	}
	```

	Server HXX writes it as it is, without escaping, like `PostContent`:
	it is HTML that WordPress already rendered with its own escaping,
	exactly the HTML a hand-written theme prints with the same template
	tag. It is its own type, not `ServerMarkup`, not `PostContent` and not
	`String`: it has no constructor and no conversion from or to any of
	them, so a string that happens to contain markup cannot become one, and
	server HXX refuses it in an attribute. At run time it is the PHP string
	that the theme's generated template reader got from the template tag.

	Only that reader produces one. A plugin loader cannot return it: the
	loader runs in the plugin's private runtime, where stock Haxe can turn
	any `String` into it with an unchecked conversion, so `WordPress.plugin`
	refuses it in a loader's result (`WPHX7501`).

	It declares no members: reflaxe.php reads an abstract over `String` as a
	plain string only while it declares none, as for `ServerMarkup`.

	The run-time URL check of a theme covers a post's `link` and the site's
	`homeUrl`; links inside core's HTML (`comments`, `pagination`, a menu,
	the logo) get `esc_url` only, as in a hand-written theme (ADR-012).
**/
abstract TemplateTagHtml(String) {}
