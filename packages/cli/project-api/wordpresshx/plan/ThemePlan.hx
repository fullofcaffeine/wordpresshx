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

	/** One template per hierarchy slot, in declared order; `Index` is always among them. */
	final templates:Array<ThemeTemplate>;
}

/** One template: the hierarchy slot it fills and the markup function that renders it. */
typedef ThemeTemplate = {
	final slot:ThemeSlot;
	final render:ThemeRender;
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
		{field: PostContentField, type: "wordpress.hx.hxx.PostContent"},
		{field: PostClass, type: "String"}
	];

	/** The post values that only a post record of a template of one post can read. */
	public static final singular:Array<ThemeFieldType> = [
		{field: PostPageLinks, type: "wordpress.hx.hxx.TemplateTagHtml"},
		{field: PostComments, type: "wordpress.hx.hxx.TemplateTagHtml"}
	];

	public static final site:Array<ThemeFieldType> = [
		{field: SiteName, type: "String"},
		{field: SiteDescription, type: "String"},
		{field: SiteHomeUrl, type: "wordpress.hx.output.ValidatedUrl"}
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

	final SiteName = "name";
	final SiteDescription = "description";
	final SiteHomeUrl = "homeUrl";

	/** `get_the_posts_pagination()`: links to the other pages of the Loop's posts, empty when there is one page. */
	final RequestPagination = "pagination";

	/** `get_the_archive_title()`, such as `Category: <span>News</span>`. */
	final RequestArchiveTitle = "archiveTitle";

	/** `get_search_query( false )`: the search terms as the visitor wrote them, which markup escapes. */
	final RequestSearchQuery = "searchQuery";
}
