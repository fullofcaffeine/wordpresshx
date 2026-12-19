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
	final location:PluginSourceRange;
}

/**
	What a render function takes, its one parameter: the current post of the
	Loop as one record (`post`), the Loop's posts as a list of records
	(`posts`), or the site as one record (`site`, for the header and
	footer). `fields` are the record's fields in name order; each is one
	value that the generated template reader reads from WordPress.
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
}

/**
	A hierarchy slot and its template file: WordPress's template hierarchy
	looks for `<slot>.php` in the theme.
**/
enum abstract ThemeSlot(String) to String {
	/** `index.php`, which WordPress uses when no other template fits, and which every theme needs. */
	final IndexSlot = "index";

	/** `single.php`, for a single post of any post type without its own `single-<type>.php`. */
	final SingleSlot = "single";

	/** The template's file name in the theme folder. */
	public function fileName():String {
		return this + ".php";
	}
}

/**
	The values a template record can read, each with the type WordPress gives
	it, as `WordPress.theme` checks a record and the wphx theme plan reader
	checks the plan: `post` for a template, `site` for the header and footer.
**/
class ThemeFields {
	public static final post:Array<{field:ThemeField, type:String}> = [
		{field: PostId, type: "Int"},
		{field: PostTitle, type: "String"},
		{field: PostLink, type: "wordpress.hx.output.ValidatedUrl"},
		{field: PostDate, type: "String"},
		{field: PostContentField, type: "wordpress.hx.hxx.PostContent"}
	];

	public static final site:Array<{field:ThemeField, type:String}> = [
		{field: SiteName, type: "String"},
		{field: SiteDescription, type: "String"},
		{field: SiteHomeUrl, type: "wordpress.hx.output.ValidatedUrl"}
	];
}

/** One value a template record can read: a field of the current post, or of the site. */
enum abstract ThemeField(String) to String {
	final PostId = "id";
	final PostTitle = "title";
	final PostLink = "link";
	final PostDate = "date";
	final PostContentField = "content";
	final SiteName = "name";
	final SiteDescription = "description";
	final SiteHomeUrl = "homeUrl";
}
