package wordpresshx.plan;

import wordpresshx.plan.PluginPlan.PluginPhpOptions;
import wordpresshx.plan.PluginPlan.PluginSourceRange;

/**
	What `WordPress.theme` collected at compile time, as the macro writes it
	and `wphx` reads it back (`ThemePlanCodec` defines the JSON once for both
	directions).

	A theme is a classic WordPress theme: WordPress's template hierarchy picks
	one of its PHP templates for each request, and each template prints the
	markup of one server HXX function. The plan describes WordPress
	semantics only; `php` holds the one PHP-specific value, the namespace of
	the generated classes.
**/
typedef ThemePlan = {
	final slug:String;
	final profile:String;
	final name:String;
	final description:String;
	final version:String;
	final author:String;
	final license:String;

	/** `"false"` unless the declaration names the theme's own update server. */
	final updateUri:String;

	final php:PluginPhpOptions;
	final location:PluginSourceRange;

	/** The author's stylesheet, a `.css` file in an asset root, by its path from the project root; null when the theme has none. */
	final stylesheet:Null<String>;

	/** The markup function the shell prints in `header.php` after `wp_body_open()`; null when the header has no markup of its own. */
	final header:Null<ThemeRender>;

	/** The markup function the shell prints in `footer.php` before `wp_footer()`; null when the footer has no markup of its own. */
	final footer:Null<ThemeRender>;

	/** The generated templates, one per hierarchy slot, in declared order. */
	final templates:Array<ThemeTemplate>;

	/**
		The hand-written PHP templates (`Templates.external`), in declared
		order. A slot is in `templates` or here, never in both, and `Index` is
		in one of them.
	**/
	final externalTemplates:Array<ThemeExternalTemplate>;

	/** The features the theme turns on with `add_theme_support`, in declared order, besides those every theme gets. */
	final supports:Array<ThemeSupportName>;

	/** The menu locations, in declared order. */
	final menus:Array<ThemeMenu>;
}

/** One menu location: its name, which a site record reads as a field, its description, and what it shows without a menu. */
typedef ThemeMenu = {
	final location:String;
	final description:String;
	final fallback:ThemeMenuFallback;
}

/** What a menu location shows while no menu is assigned to it. */
enum abstract ThemeMenuFallback(String) to String {
	/** Nothing: `'fallback_cb' => false`. */
	final NoMenuFallback = "none";

	/** The site's pages: `'fallback_cb' => 'wp_page_menu'`. */
	final PageListFallback = "page-list";
}

/** A feature of `add_theme_support` that a theme declares, by WordPress's name. */
enum abstract ThemeSupportName(String) to String {
	final CustomLogoSupport = "custom-logo";
	final PostThumbnailsSupport = "post-thumbnails";
	final BlockStylesSupport = "wp-block-styles";
	final ResponsiveEmbedsSupport = "responsive-embeds";

	/** The `ThemeSupport` constructor that names this support in `supports`. */
	public function constructorName():String {
		return switch (abstract) {
			case CustomLogoSupport: "CustomLogo";
			case PostThumbnailsSupport: "PostThumbnails";
			case BlockStylesSupport: "OpinionatedBlockStyles";
			case ResponsiveEmbedsSupport: "ResponsiveEmbeds";
		};
	}
}

/** One template: the hierarchy slot it fills and the markup function that renders it. */
typedef ThemeTemplate = {
	final slot:ThemeSlot;
	final render:ThemeRender;
}

/**
	A template that stays hand-written PHP: the slot it fills, and the path,
	from the project root, of its `.php` file in an asset root, which wphx
	copies as it is to the slot's file.
**/
typedef ThemeExternalTemplate = {
	final slot:ThemeSlot;
	final path:String;
}

/** A markup-package function that a generated template calls, with the WordPress values it takes. */
typedef ThemeRender = {
	final className:String;
	final methodName:String;
	final locals:ThemeLocals;

	/**
		The record of the request's values that a template of a list of posts
		takes as its second parameter, such as the posts' pagination; null
		when it takes none.
	**/
	final request:Null<ThemeLocals>;

	final location:PluginSourceRange;
}

/**
	One parameter of a render function: the current post of the Loop as one
	record (`post`), the Loop's posts as a list of records (`posts`), the
	site as one record (`site`, for the header, the footer and `NotFound`),
	or the request's values as one record (`request`, the second parameter
	of a list template). `fields` are the record's fields in name order; each
	is one value that the generated template reader reads from WordPress.
	(reflaxe.php compiles a markup function that takes at least one value,
	so there is no form that takes nothing.)
**/
typedef ThemeLocals = {
	final kind:ThemeLocalsKind;

	/** The parameter's name. */
	final parameter:String;

	final fields:Array<ThemeField>;

	/** The menu locations that a site record reads, by their fields' names, in name order; empty for every other record. */
	final menus:Array<String>;
}

enum abstract ThemeLocalsKind(String) to String {
	final OnePost = "post";
	final PostList = "posts";
	final SiteRecord = "site";
	final RequestRecord = "request";
}

/**
	A hierarchy slot and its template file: WordPress's template hierarchy
	looks for `<slot>.php` in the theme.
**/
enum abstract ThemeSlot(String) to String {
	/** `index.php`, which WordPress uses when no other template fits, and which every theme needs. */
	final IndexSlot = "index";

	/** `single.php`, for a single post of any post type but pages without its own `single-<type>.php`. */
	final SingleSlot = "single";

	/** `page.php`, for a page without its own page template. */
	final PageSlot = "page";

	/** `archive.php`, for a category, tag, custom taxonomy, author, date or post type archive without its own template. */
	final ArchiveSlot = "archive";

	/** `front-page.php`, for the site's front page, whether it lists the latest posts or shows a static page. */
	final FrontPageSlot = "front-page";

	/** `search.php`, for search results. */
	final SearchSlot = "search";

	/** `404.php`, for a request that found nothing. */
	final NotFoundSlot = "404";

	/** The template's file name in the theme folder. */
	public function fileName():String {
		return this + ".php";
	}

	/** The `TemplateSlot` constructor that names this slot in a `Templates.of` call. */
	public function slotName():String {
		return switch (abstract) {
			case IndexSlot: "Index";
			case SingleSlot: "Single";
			case PageSlot: "Page";
			case ArchiveSlot: "Archive";
			case FrontPageSlot: "FrontPage";
			case SearchSlot: "Search";
			case NotFoundSlot: "NotFound";
		};
	}

	/** The name of the template reader's method for this slot, a PHP identifier. */
	public function method():String {
		return switch (abstract) {
			case FrontPageSlot: "frontPage";
			case NotFoundSlot: "notFound";
			case _: this;
		};
	}
}

/** A value a record can read, with the type WordPress gives it. */
typedef ThemeFieldType = {
	final field:ThemeField;
	final type:String;
}

/**
	The values a template record can read at each place, each with the type
	WordPress gives it, as `WordPress.theme` checks a record and the wphx
	theme plan reader checks the plan.

	- A template of a list of posts (`Index`, `FrontPage`, `Archive`,
	  `Search`) takes `posts`, a list of post records, and may take a second
	  record of the request's values.
	- A template of one post (`Single`, `Page`) takes `post`, the current
	  post, or `posts`; its post records can also read the post's page links
	  and comments.
	- `NotFound`, the header and the footer take `site`.
**/
class ThemeFields {
	/** The slots, in the order the docs and messages list them. */
	public static final slots:Array<ThemeSlot> = [
		IndexSlot,
		SingleSlot,
		PageSlot,
		ArchiveSlot,
		FrontPageSlot,
		SearchSlot,
		NotFoundSlot
	];

	/** The post values every post record can read. */
	public static final post:Array<ThemeFieldType> = [
		{field: PostId, type: "Int"},
		{field: PostTitle, type: "String"},
		{field: PostLink, type: "wordpress.hx.output.ValidatedUrl"},
		{field: PostDate, type: "String"},
		{field: PostClass, type: "String"},
		{field: PostThumbnail, type: "wordpress.hx.hxx.TemplateTagHtml"},
		{field: PostContentField, type: "wordpress.hx.hxx.PostContent"}
	];

	/** The post values that only a post record of a template of one post can read. */
	public static final singular:Array<ThemeFieldType> = [
		{field: PostPageLinks, type: "wordpress.hx.hxx.TemplateTagHtml"},
		{field: PostComments, type: "wordpress.hx.hxx.TemplateTagHtml"}
	];

	public static final site:Array<ThemeFieldType> = [
		{field: SiteName, type: "String"},
		{field: SiteDescription, type: "String"},
		{field: SiteHomeUrl, type: "wordpress.hx.output.ValidatedUrl"},
		{field: SiteCustomLogo, type: "wordpress.hx.hxx.TemplateTagHtml"}
	];

	/** The supports a theme can declare, in the order the docs and messages list them. */
	public static final supports:Array<ThemeSupportName> = [
		CustomLogoSupport,
		PostThumbnailsSupport,
		BlockStylesSupport,
		ResponsiveEmbedsSupport
	];

	/** The support without which WordPress gives no value for `field`, and what the value is; null for a field that needs none. */
	public static function requiredSupport(field:ThemeField):Null<{support:ThemeSupportName, value:String}> {
		return switch field {
			case SiteCustomLogo: {support: CustomLogoSupport, value: "the site's custom logo"};
			case PostThumbnail: {support: PostThumbnailsSupport, value: "the post's featured image"};
			case _: null;
		};
	}

	/**
		The address that the `License URI` header gives for a license wphx
		knows, by its SPDX identifier; null for any other, whose author writes
		no `License URI` (Theme Check then reports it).
	**/
	public static function licenseUri(license:String):Null<String> {
		return switch license {
			case "GPL-2.0-or-later" | "GPL-2.0-only": "https://www.gnu.org/licenses/gpl-2.0.html";
			case "GPL-3.0-or-later" | "GPL-3.0-only": "https://www.gnu.org/licenses/gpl-3.0.html";
			case "MIT": "https://opensource.org/licenses/MIT";
			case _: null;
		};
	}

	/**
		The record field that reads the menu location `location`: the name
		itself, or for a name of lowercase words joined by hyphens, as many
		WordPress themes use (`footer-menu`, `menu-1`), the words in camel case
		(`footerMenu`, `menu1`). A theme that replaces a PHP theme of the same
		slug keeps that theme's location names, under which WordPress keeps the
		menus assigned to them.
	**/
	public static function menuField(location:String):String {
		final words = location.split("-");
		return words[0] + [
			for (index in 1...words.length)
				words[index].charAt(0).toUpperCase() + words[index].substr(1)
		].join("");
	}

	/**
		Why `location` cannot name a menu location, or null when it can: a
		location is read as the record field `menuField(location)`, so it is a
		Haxe field's name (a lowercase letter, then letters, digits and
		underscores) or lowercase words joined by hyphens, at most 32
		characters long, and its field is no keyword and not the name of a
		value that a record reads otherwise, of the site, a post or the
		request.
	**/
	public static function menuLocationProblem(location:String):Null<String> {
		final field = menuField(location);
		return if (!~/^[a-z][A-Za-z0-9_]*(-[a-z0-9]+)*$/.match(location)) {
			"is not a name that a record can read as a field: a lowercase letter, then letters, digits and underscores, or lowercase words joined by hyphens";
		} else if (location.length > 32) {
			"is longer than 32 characters";
		} else if (KEYWORDS.indexOf(field) >= 0) {
			"is read as the field `" + field + "`, a Haxe keyword, which no record field can be named";
		} else if (Lambda.exists(site, value -> (value.field : String) == field)) {
			"is read as the field `" + field + "`, the name of a site value that a record reads";
		} else if (Lambda.exists(post.concat(singular).concat([pagination, archiveTitle, searchQuery]), value -> (value.field : String) == field)) {
			"is read as the field `" + field + "`, the name of a value of a post or of the request, which a record reads under that name";
		} else {
			null;
		};
	}

	/**
		Why `description` cannot describe a menu location, or null when it
		can: Appearance > Menus shows it and the location's `<nav>` is
		labelled with it, so it is one line of text without spaces at either
		end.
	**/
	public static function menuDescriptionProblem(description:String):Null<String> {
		return if (description.length == 0) {
			"is empty";
		} else if (StringTools.trim(description) != description) {
			"has spaces at its start or end";
		} else if (~/[\x00-\x1f\x7f]/.match(description)) {
			"holds a line break or another control character";
		} else {
			null;
		};
	}

	/*
		Haxe's keywords, which no field can be named. The two keywords that turn
		type checking off are left out: the repository's weak-type guard refuses
		those words in every Haxe file, so a location named after one meets
		Haxe's own parse error where its field is written.
	 */
	static final KEYWORDS = [
		"abstract",
		"break",
		"case",
		"catch",
		"class",
		"continue",
		"default",
		"do",
		"dynamic",
		"else",
		"enum",
		"extends",
		"extern",
		"false",
		"final",
		"for",
		"function",
		"if",
		"implements",
		"import",
		"in",
		"inline",
		"interface",
		"macro",
		"new",
		"null",
		"operator",
		"overload",
		"override",
		"package",
		"private",
		"public",
		"return",
		"static",
		"switch",
		"this",
		"throw",
		"true",
		"try",
		"typedef",
		"using",
		"var",
		"while"
	];

	static final pagination:ThemeFieldType = {field: RequestPagination, type: "wordpress.hx.hxx.TemplateTagHtml"};
	static final archiveTitle:ThemeFieldType = {field: RequestArchiveTitle, type: "wordpress.hx.hxx.TemplateTagHtml"};
	static final searchQuery:ThemeFieldType = {field: RequestSearchQuery, type: "String"};

	/**
		`fields` in the order the template reader reads them: the order of the
		lists above, the order a hand-written theme prints them in (the title
		before the content, the comments last). Reading the content before
		the comments matters: WordPress loads the first images of the main
		Loop without `loading="lazy"`, and the comments' avatars count among
		them.
	**/
	public static function readOrder(fields:Array<ThemeField>):Array<ThemeField> {
		final order = [
			for (value in post.concat(singular).concat(site).concat([pagination, archiveTitle, searchQuery]))
				value.field
		];
		final sorted = fields.copy();
		sorted.sort((left, right) -> order.indexOf(left) - order.indexOf(right));
		return sorted;
	}

	/** Whether WordPress shows one post at `slot`, so that its template may read the post's page links and comments. */
	public static function isSingular(slot:ThemeSlot):Bool {
		return slot == SingleSlot || slot == PageSlot;
	}

	/** Whether the template at `slot` lists the Loop's posts, and may take a record of the request's values. */
	public static function isList(slot:ThemeSlot):Bool {
		return slot == IndexSlot || slot == FrontPageSlot || slot == ArchiveSlot || slot == SearchSlot;
	}

	/** What the first parameter of the render function at `slot` may be. */
	public static function kinds(slot:ThemeSlot):Array<ThemeLocalsKind> {
		return isSingular(slot) ? [OnePost, PostList] : isList(slot) ? [PostList] : [SiteRecord];
	}

	/** The values a post record at `slot` can read; none for `NotFound`. */
	public static function postFields(slot:ThemeSlot):Array<ThemeFieldType> {
		return isSingular(slot) ? post.concat(singular) : isList(slot) ? post : [];
	}

	/** The values the record of the request at `slot` can read; none where the template takes no such record. */
	public static function requestFields(slot:ThemeSlot):Array<ThemeFieldType> {
		return switch slot {
			case IndexSlot | FrontPageSlot: [pagination];
			case ArchiveSlot: [pagination, archiveTitle];
			case SearchSlot: [pagination, searchQuery];
			case _: [];
		};
	}
}

/** One value a template record can read: a field of the current post, of the site, or of the request. */
enum abstract ThemeField(String) to String {
	final PostId = "id";
	final PostTitle = "title";
	final PostLink = "link";
	final PostDate = "date";
	final PostContentField = "content";

	/** The post's classes, as `post_class()` writes them: `implode( ' ', get_post_class() )`. */
	final PostClass = "postClass";

	/** The links to the pages of a post split with `<!--nextpage-->`: `wp_link_pages()`, empty for a post of one page. */
	final PostPageLinks = "pageLinks";

	/** What `comments_template()` prints: the theme's generated `comments.php`. */
	final PostComments = "comments";

	/** `get_the_post_thumbnail()`: the post's featured image, empty without one; needs `PostThumbnails`. */
	final PostThumbnail = "thumbnail";

	final SiteName = "name";
	final SiteDescription = "description";
	final SiteHomeUrl = "homeUrl";

	/** `get_custom_logo()`: the logo, linked to the front page, empty without one; needs `CustomLogo`. */
	final SiteCustomLogo = "customLogo";

	/** `get_the_posts_pagination()`: links to the other pages of the Loop's posts, empty when there is one page. */
	final RequestPagination = "pagination";

	/** `get_the_archive_title()`, such as `Category: <span>News</span>`. */
	final RequestArchiveTitle = "archiveTitle";

	/** `get_search_query( false )`: the search terms as the visitor wrote them, which markup escapes. */
	final RequestSearchQuery = "searchQuery";
}
