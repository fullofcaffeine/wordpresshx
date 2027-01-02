package wordpresshx;

#if macro
import haxe.macro.CompilationServer;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.PositionTools;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;
import wordpress.hx.build._internal.ClosedSet;
import wordpresshx._internal.AbilityMacros;
import wordpresshx._internal.AdminPageMacros;
import wordpresshx._internal.EditorNullErrors;
import wordpresshx._internal.FireMacros;
import wordpresshx._internal.NullCopies;
import wordpresshx._internal.PluginError;
import wordpresshx._internal.PluginErrors;
import wordpresshx._internal.RestCallMacros;
import wordpresshx._internal.TypedReadMacros;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanCodec;
import wordpresshx.plan.PluginPlanRules;
#end

/** Optional behavior and metadata; identity and packaging remain derived. */
typedef PluginOptions = {
	@:optional final name:String;
	@:optional final description:String;
	@:optional final version:String;
	@:optional final author:String;
	@:optional final license:String;

	/**
		The PHP namespace of the generated code, such as `"Recipe\\Cards"`;
		the slug's words when left out. Give a plugin and a theme of one site
		different namespaces: the build of one cannot see the other's.
	**/
	@:optional final namespace:String;

	/**
		The `Update URI` plugin header: the https address of the server that
		updates this plugin, such as `"https://updates.example.com/my-plugin/"`.
		Leave it out to emit `Update URI: false`.

		WordPress sends every installed plugin to the WordPress.org update check.
		WordPress.org offers no update for a plugin whose `Update URI` is set to
		anything other than its own page, `https://wordpress.org/plugins/<slug>/`.
		Without the header, a directory plugin with the same slug would be
		offered as an update and installing it would replace this plugin. For
		any other host, WordPress asks the `update_plugins_<host>` filter for
		updates, so a self-hosted plugin must answer that filter.
	**/
	@:optional final updateUri:String;

	/**
		Native WordPress actions and filters, registered in this order. Each
		entry is one `Hook.action` or `Hook.filter` call.
	**/
	@:optional final hooks:Array<HookRegistration>;

	/**
		Native WordPress REST routes. They are registered with
		`register_rest_route()` on the `rest_api_init` action, in this order.
		Each entry is one `Rest.get`, `Rest.post`, `Rest.put`, `Rest.patch`, or
		`Rest.delete` call.
	**/
	@:optional final routes:Array<RestRoute>;

	/**
		The REST namespace of every route, which WordPress puts before each
		route path: `/wp-json/<restNamespace>/<path>`. It is lowercase words
		joined by hyphens, a `/`, and a version such as `v1`, as in
		`"recipe-cards/v1"`. Leave it out to use the plugin slug followed by
		`/v1`, as WordPress's REST handbook advises: a namespace unique to the
		plugin, with a version. The namespaces in which WordPress 7.0
		registers its own routes are refused, written or derived: `wp`,
		`oembed`, `wp-site-health`, `wp-block-editor`, `wp-abilities`, and
		`batch/v1`. Other `wp-` names, such as `wp-mail-smtp/v1`, are allowed,
		although a later WordPress release could take one.
	**/
	@:optional final restNamespace:String;

	/**
		Admin settings pages under the WordPress Settings menu. Each entry is one
		`SettingsPage.of` call. WordPress registers, renders, and saves
		them through its Settings API.
	**/
	@:optional final settings:Array<SettingsPageRegistration>;

	/**
		Custom post types, each with its post meta. Each entry is one
		`PostTypes.of` call. WordPress registers them in this order on
		`init`, with `register_post_type` and `register_post_meta`.
	**/
	@:optional final postTypes:Array<PostTypeRegistration>;

	/**
		Custom taxonomies, each attached to post types. Each entry is one
		`Taxonomies.of` call. WordPress registers them in this order on
		`init`, with `register_taxonomy`, before the post types.
	**/
	@:optional final taxonomies:Array<TaxonomyRegistration>;

	/**
		Admin notices, the messages at the top of an admin screen. Each entry
		is one `AdminNotice.of` call. WordPress shows them on the
		`admin_notices` action with `wp_admin_notice()`, in this order.
	**/
	@:optional final notices:Array<AdminNoticeRegistration>;

	/**
		Admin pages under the WordPress Tools menu, each with a body of
		server HXX and the actions that its forms run. Each entry is one
		`AdminPage.of` call.
	**/
	@:optional final adminPages:Array<AdminPageRegistration>;

	/**
		The public static method that WordPress calls when a site owner
		activates the plugin, such as `Setup.activate`. It returns `Void` and
		takes nothing, or `(networkWide:Bool)`, then optionally settings
		classes of the plugin, as a hook callback does. It runs in the
		plugin's Haxe runtime; the generated plugin file registers it with
		`register_activation_hook`.

		WordPress calls it in the request that activates the plugin, after
		`init` and the other early hooks of that request have fired, so the
		plugin's own hooks on them do not run in that request. Anything it
		prints makes WordPress report "The plugin generated unexpected
		output", and an exception it throws stops the activation. WordPress
		skips it when another plugin or a script activates the plugin
		silently or writes the active plugins option directly, so code that
		every site needs must not rely on it alone. Activated for a whole
		network, the plugin gets `networkWide` true and the method runs
		once, on the main site, not on each site.
	**/
	@:optional final onActivate:() -> Void;

	/**
		The public static method that WordPress calls when a site owner
		deactivates the plugin, such as `Setup.deactivate`. It returns `Void`
		and takes nothing, or `(networkDeactivating:Bool)`, then optionally
		settings classes. It runs in the plugin's Haxe runtime; the generated
		plugin file registers it with `register_deactivation_hook`. WordPress
		skips it for a silent deactivation, and `networkDeactivating` is true
		when the plugin is deactivated for a whole network, where the method
		runs once.
	**/
	@:optional final onDeactivate:() -> Void;

	/**
		A public static method `() -> Void` that the generated `uninstall.php`
		calls when a site owner deletes the plugin, once on each site, before
		that site's settings options are deleted. Use it for data that the
		plugin's settings do not hold.

		It runs in the plugin's Haxe runtime. `uninstall.php` checks the
		runtime's site requirements once, when it starts, on the site
		WordPress runs it from (on a network, the main site, whose charset
		decides for every site). Where the runtime cannot start, the options
		are still deleted on every site, the method is skipped on every site,
		and PHP's error log gets a WPHX5207 line that says so.

		An exception it throws stops the uninstall: on a network, the sites
		after it keep their data, and WordPress keeps the plugin's files.
		Deleting the plugin again runs the method again on the sites it
		already cleaned, and a very large network can stop the same way at
		PHP's time limit, so the method must be idempotent.
	**/
	@:optional final onUninstall:() -> Void;

	/**
		Whether deleting the plugin keeps its settings options. By default
		(`false`), the generated `uninstall.php` deletes every option of the
		plugin's settings with `delete_option`, on every site of a
		multisite network, when a site owner deletes the plugin. It deletes
		exactly those option names, each of which starts with the plugin's
		option prefix and is none of the options WordPress 7.0 uses as far as
		`PluginPlanRules.coreOption` knows them, and never all options that
		start with the prefix: a plugin whose slug extends this one's, such
		as `recipe-cards-pro` for `recipe-cards`, has options with the same
		prefix.

		Set it to `true` to keep the options, for example so that a site
		owner who reinstalls the plugin finds the settings again. `onUninstall`
		still runs.
	**/
	@:optional final keepDataOnUninstall:Bool;

	/**
		PHP files that declare the functions and classes of another plugin
		that your externs name, such as `["../old-shop/old-shop.php"]`: the
		plugin's own files, or its published stubs. Each is a path from the
		project root, and may start with `../`.

		`wphx` checks the names in the PHP that it generates. It knows those
		of WordPress and PHP; it reads these files to find the others, so a
		misspelt or removed function stops the build. It never runs the files,
		and they are not in the plugin's ZIP. The check says nothing about the
		site: when the other plugin is not active there, a call of its
		function is a PHP error.
	**/
	@:optional final externPhp:Array<String>;

	/**
		Gutenberg blocks, in inserter registration order. Each entry is one
		`Blocks.dynamicBlock` or `Blocks.staticBlock` call. wphx writes a
		`block.json` for each block, one editor script that registers all of
		them, and the PHP that registers each block with WordPress.
	**/
	@:optional final blocks:Array<BlockRegistration>;

	/**
		What the plugin adds to the block editor besides blocks: each entry is
		one `Editor.sidebar`, `Editor.metaPanel`, `Editor.store` or
		`Editor.onLoad` call. wphx
		builds them, in this order, into the plugin's editor extensions script
		(`editor/extensions.js`), separate from its block script, and the
		generated PHP enqueues it in every block editor except the widgets
		editors.
	**/
	@:optional final editor:Array<EditorRegistration>;
}

/** Compile-time marker for one collected `editor` entry. */
final class EditorRegistration {
	/** The value every `Editor.sidebar`, `Editor.metaPanel`, `Editor.store` and `Editor.onLoad` call expands to; never emitted. */
	@:noCompletion public static final collected:EditorRegistration = null;

	function new() {}
}

/**
	What a plugin adds to the block editor besides blocks. List each in
	`WordPress.plugin({editor: [...]})`:

	```haxe
	editor: [
		Editor.store(TodoStore.store),
		Editor.onLoad(TodoStore.watch),
		Editor.sidebar(TodoPanel.render, {title: "Todo board", postTypes: ["post"]}),
		Editor.metaPanel(Task, {title: "Task details"})
	]
	```

	`Editor.metaPanel` names a post type class of `postTypes`; each other
	entry names a public static member of a class in the editor package,
	`<entry package>.editor`: browser code that only the editor compiles
	type. The plugin's editor extensions script runs the entries, in this
	order, when it loads; the generated PHP enqueues it on
	`enqueue_block_editor_assets`, except in the widgets editors, where
	WordPress does not allow the `wp-editor` script a sidebar needs. The
	block script is a separate bundle, so a class that both use is in each.
**/
final class Editor {
	/**
		A sidebar of the block editor, with its entry in the editor's Options
		menu:

		```haxe
		Editor.sidebar(Runway.render, {title: "Todo Studio readiness", postTypes: ["post"]})
		```

		The view is a public static function `() -> ReactNode`, the sidebar's
		content; the editor renders it as its own component, so it may call
		hooks. `title` is a literal string that heads the sidebar and labels
		its menu entry, translated with `__` and the plugin's text domain, its
		slug. `postTypes` lists the post types whose editor shows the sidebar:
		a post type class of the plugin, `Post`, `Page`, or a name in quotes,
		such as another plugin's `"shop_order"`; the plugin's own post type
		in quotes gets a warning (`WPHX7611`) that suggests its class. Without
		it, the post editor and the site editor show it for anything.

		The sidebar is registered in WordPress's editor plugin registry under
		the plugin slug and the view's class name in lowercase words joined by
		hyphens: `Runway` in `todo-readiness` is `todo-readiness-runway`, which
		also names the sidebar. WordPress stores which sidebar is open and
		pinned under that name, so `name: "todo-readiness-runway"` keeps it
		when the class is renamed.

		`view` and `options` are both required: a call without arguments is
		the error `WPHX7062`, and one without options `WPHX7063`. They are
		optional in the signature only, so that an editor can complete the
		view before the options are written.
	**/
	public static macro function sidebar(?view:ExprOf<haxe.Constraints.Function>, ?options:Expr):ExprOf<EditorRegistration> {
		return WordPress.collectEditorEntry(wordpresshx.plan.PluginPlan.PluginEditorKind.Sidebar, view, options);
	}

	/**
		A typed `@wordpress/data` store that the editor script registers with
		WordPress's data registry: a public static field of type
		`TypedDataStore<State, Action>` (from `DataStore.define`). `store` is
		required: a call without it is the error `WPHX7062`.
	**/
	public static macro function store(?store:Expr):ExprOf<EditorRegistration> {
		return WordPress.collectEditorEntry(wordpresshx.plan.PluginPlan.PluginEditorKind.Store, store, null);
	}

	/**
		A public static function `() -> Void` that the editor script calls
		once when it loads, for what the other entries do not declare: a
		subscription, a filter of `@wordpress/hooks`, or another
		registration. `callback` is required: a call without it is the error
		`WPHX7062`.
	**/
	public static macro function onLoad(?callback:ExprOf<() -> Void>):ExprOf<EditorRegistration> {
		return WordPress.collectEditorEntry(wordpresshx.plan.PluginPlan.PluginEditorKind.OnLoad, callback, null);
	}

	/**
		A panel of the block editor's Document settings that edits the post
		meta of one post type of the plugin.

		```haxe
		Editor.metaPanel(Task)
		```

		The post type is a post type class that `postTypes` declares, with
		fields and with `Editor` in its `supports`, so that WordPress opens
		its posts in the block editor. The panel heading and Preferences entry
		use the singular label from `PostTypes.of` unless you supply a literal
		`title`. Both use `__` with the plugin's text domain, its slug.

		The panel has one control per field, in the class's order, labelled
		with the field's label: a text field for a `String`, a number field
		for an `Int`, which writes only a whole number from -2147483648 to
		2147483647 and says so while its text is anything else, a toggle for a
		`Bool`, and a list to choose from for an enum abstract over `String`,
		labelled with its constants' names in words or their `@:label`. Each shows the post's value, or the field's default when
		the post stores none, and edits the post as the block editor edits
		it, so an edit is an undo level and is saved with the post.

		`controls`, the other option, changes that per field, by the class's
		field name: `Hidden` leaves the field out of the panel, and a public
		static function of the editor package, a component that takes the
		field's `MetaControl` (`wordpress.hx.gutenberg.editor.MetaControl`)
		and returns `BrowserNode`, replaces its control:

		```haxe
		Editor.metaPanel(Task, {title: "Task details", controls: {estimate: TaskControls.estimate, done: Hidden}})
		```

		The component's `MetaControl<T>` must be of the field's type: an
		`Int` field takes `MetaControl<Int>`. A key that is no field of the
		class, a field listed twice, and a `controls` that hides every field
		are compile errors.

		The panel shows only the fields that the current user may write in the
		post (`edit_post_meta`, which the REST API asks before it saves a
		value: the user may edit the post and has the field's `auth`
		capability). The plugin's PHP tells the editor, in its settings
		(`block_editor_settings_all`), which those are for the post it opens;
		a user who may write none gets no panel. WordPress keeps whether the
		panel is open, closed at first, in each user's preferences, under the
		editor plugin `<slug>-<class>-meta`: `task-board-task-meta` for `Task`
		in `task-board`. A slug that starts with a digit, which no editor
		plugin name may, gives `my-<slug>-<class>-meta`: `my-2fa-shop-task-meta`
		in `2fa-shop`.

		Only the post type is required. A call without arguments gives
		`WPHX7062`. Omit the options or pass just `controls` to keep the
		post type's singular label.
	**/
	public static macro function metaPanel(?postType:Expr, ?options:Expr):ExprOf<EditorRegistration> {
		return WordPress.collectMetaPanel(postType, options);
	}
}

/**
	A value of `Editor.metaPanel`'s `controls` that is no component:
	`controls: {done: Hidden}` leaves the field `done` out of the panel.
	`Hidden` removes the control, not the write: a save of the post sends
	the value that the editor loaded, and the REST API still lets every user
	who may edit the post write the field. To keep users from writing it,
	give it an `auth` capability in `PostTypes.of`.
**/
enum abstract PanelControl(String) {
	/** No control: the field is left out of the panel. */
	final Hidden = "hidden";
}

/** Compile-time marker for one collected block. */
final class BlockRegistration {
	/** The value every `Blocks.dynamicBlock` and `Blocks.staticBlock` call expands to; never emitted. */
	@:noCompletion public static final collected:BlockRegistration = null;

	function new() {}
}

/**
	A Gutenberg block of the plugin. List it in
	`WordPress.plugin({blocks: [...]})`.

	The first argument is the block's attributes class: each public field is
	one attribute, and its initializer gives the type and the default. The
	block's name is the plugin slug and the class name in lowercase words
	joined by hyphens: `Recipe` in `recipe-cards` is `recipe-cards/recipe`.
	WordPress stores the name in every post that uses the block, so once the
	block is in use, keep it with `name: "recipe-cards/recipe"` if the class
	is renamed.

	The edit view (and a static block's save view) is browser code in the
	editor package, `<entry package>.editor`, which only the editor compile
	types. A dynamic block's render function is server HXX in the markup
	package, `<entry package>.markup`, which only the server compiles type.
	Each compile sees the other side's package as empty classes, so Site.hx
	may import both.
**/
final class Blocks {
	/**
		A block whose front end the server renders on every page view, from
		the attributes that the post stores:

		```haxe
		Blocks.dynamicBlock(Recipe, {
			title: "Recipe card",
			category: Widgets,
			edit: RecipeEditor.edit,
			render: RecipeCard.render
		})
		```

		`render` is a public static function of the markup package that
		returns `ServerMarkup` and takes, in this order: the attributes class;
		the `context` class when the block names one; a `BlockContent` when it
		wants the block's inner content; what `load` returns when the block has
		a loader; then any settings classes. The attributes class is a
		`@:structInit final class` whose fields are `String`, `Int` or `Bool`,
		as a settings class is.

		Three options are not `block.json` values; wphx writes `block.json`'s
		`usesContext`, `style` and `viewScript` from them:

		- `context`: a `@:structInit final class` whose fields are the context
		  values the render function reads, such as `postId`, `postType` and
		  a Query Loop's `queryId`, each with its default. Use `@:key("acme/tone")`
		  on a field to read a namespaced value from a parent block. An
		  edit view can take this class as a second parameter after its
		  `EditProps` to read the current values in the editor;
		- `style`: the block's stylesheet, a `.css` file in an asset root, by
		  its path from the project root, such as `"assets/card.css"`, which
		  WordPress loads in the editor and on the front end;
		- `viewScript`: a public static `() -> Void` function of the editor
		  package, which runs on a public page displaying this block.

		`providesContext` can name a context class whose keyed fields map
		to saved attributes of the same names and types. The other fields
		are the block's `block.json` metadata.

		`attributes` and `options` are both required: a call without
		arguments is the error `WPHX7062`, and one without options
		`WPHX7063`. They are optional in the signature only, so that an
		editor can complete the attributes class before the options are
		written.
	**/
	public static macro function dynamicBlock(?attributes:Expr, ?options:Expr):ExprOf<BlockRegistration> {
		return WordPress.collectBlock(true, attributes, options);
	}

	/**
		A block whose front end is the HTML its `save` view writes into the
		post:

		```haxe
		Blocks.staticBlock(Note, {title: "Note", category: Text, edit: NoteViews.edit, save: NoteViews.save})
		```

		As on a dynamic block, `providesContext` can name a context class
		whose keyed fields map to saved attributes of the same names and types.

		`deprecations` lists earlier saved forms as
		`Blocks.deprecated(OldNote, {version: "1.0.0", save: ..., migrate: ...})`.
		`transforms` turns it into other blocks of the plugin, or them into it:
		`transforms: {from: [{block: Card, transform: NoteTransforms.fromCard}]}`,
		where the function maps `Card` to `Note`, or `Array<Card>` to `Note` to
		merge several selected cards.

		`attributes` and `options` are both required, as they are for
		`dynamicBlock`.
	**/
	public static macro function staticBlock(?attributes:Expr, ?options:Expr):ExprOf<BlockRegistration> {
		return WordPress.collectBlock(false, attributes, options);
	}

	/**
		An earlier saved form of a static block, listed only in its
		`deprecations`. `attributes` and `options` are both required, as they
		are for `staticBlock`.
	**/
	public static macro function deprecated(?attributes:Expr, ?options:Expr):Expr {
		return WordPress.deprecatedOutsideBlock(attributes, options);
	}
}

enum abstract WordPressTarget(String) {
	final Plugin = "plugin";
	final Theme = "theme";
}

typedef PluginDefinition = {
	final target:WordPressTarget;
}

typedef ThemeDefinition = {
	final target:WordPressTarget;
}

/**
	A classic WordPress theme's metadata, shell and templates. Identity and
	packaging are derived: the slug and text domain are the project's
	`projectId`, and the theme folder and ZIP are named after it.
**/
typedef ThemeOptions = {
	/** The `Theme Name` header; the project ID in words when left out. */
	@:optional final name:String;

	@:optional final description:String;
	@:optional final version:String;
	@:optional final author:String;
	@:optional final license:String;

	/**
		The PHP namespace of the generated code, such as
		`"Quiet\\Press_Theme"`; the slug's words and `_Theme` when left out.
		Give a plugin and a theme of one site different namespaces: the build
		of one cannot see the other's.
	**/
	@:optional final namespace:String;

	/**
		The `Update URI` theme header, which WordPress reads for themes since
		6.1 as it does for plugins: the https address of the server that
		updates this theme. Leave it out to write `Update URI: false`, so that
		WordPress never offers a WordPress.org theme of the same slug as an
		update of this one.
	**/
	@:optional final updateUri:String;

	/**
		The theme's stylesheet: the path, from the project root, of a `.css`
		file in one of the project's asset roots, such as
		`"assets/theme.css"`. It is optional and hand-written; wphx copies it
		to `css/` in the theme and enqueues it after `style.css`.
	**/
	@:optional final stylesheet:String;

	/**
		The features of WordPress the theme turns on with `add_theme_support`,
		such as `[CustomLogo, PostThumbnails]`. `title-tag`,
		`automatic-feed-links` and `html5` are always on.
	**/
	@:optional final supports:Array<ThemeSupport>;

	/**
		The theme's menu locations, each one `MenuLocations.of(location,
		description)` call, which Appearance > Menus lists. A record of the
		header, the footer or `NotFound` reads each as a field named after
		its location, such as `final primary:TemplateTagHtml;`.
	**/
	@:optional final menus:Array<MenuLocationRegistration>;

	/**
		The markup of the site header: a public static markup-package
		function that returns `ServerMarkup` and takes one record of the site's
		values it reads (`name`, `description`, `homeUrl`). The
		generated `header.php` prints it inside `<body>`, after
		`wp_body_open()` and the skip link.
	**/
	@:optional final header:haxe.Constraints.Function;

	/**
		The markup of the site footer, as `header`. The generated
		`footer.php` prints it after the content and before `wp_footer()`.
	**/
	@:optional final footer:haxe.Constraints.Function;

	/**
		The templates, each one `Templates.of(slot, render)` call, or one
		`Templates.external(slot, path)` call for a slot whose template stays
		hand-written PHP. `Index` is required: WordPress needs `index.php` in
		every theme.
	**/
	@:optional final templates:Array<TemplateRegistration>;
}

/** Compile-time marker for one collected `menus` entry. */
final class MenuLocationRegistration {
	/** The value every `MenuLocations.of` call expands to; never emitted. */
	@:noCompletion public static final collected:MenuLocationRegistration = null;

	function new() {}
}

/** The options of one menu location, the third argument of `MenuLocations.of`. */
typedef MenuLocationOptions = {
	/** What the location shows while no menu is assigned to it; without one, nothing. */
	@:optional final fallback:MenuFallback;
}

/**
	The menu locations of a theme declared with `WordPress.theme`:

	```haxe
	menus: [
		MenuLocations.of("primary", "Primary menu"),
		MenuLocations.of("footer-menu", "Footer menu", {fallback: PageList})
	]
	```
**/
final class MenuLocations {
	/**
		One menu location. `location` is its name, under which Appearance >
		Menus keeps the menu assigned to it: a name such as `primary`, which a
		record reads as the field `primary`, or lowercase words joined by
		hyphens, such as `footer-menu`, read as `footerMenu`, which keeps the
		names of a PHP theme that this theme replaces. `description` is what
		Appearance > Menus shows for it (translated with the theme's text
		domain, not tested in another language), and the label of the `<nav>`
		around its menu. Without `fallback`, the location shows nothing while no
		menu is assigned; with `{fallback: PageList}`, it shows the site's pages,
		in a `<nav>` with the same label.

		The generated `functions.php` registers it with `register_nav_menus`,
		and the template reader renders it with `wp_nav_menu`. A location for
		which no record of the header, the footer or `NotFound` has a field is
		a compile error (`WPHX8018`).
	**/
	public static macro function of(?location:ExprOf<String>, ?description:ExprOf<String>,
			?options:ExprOf<MenuLocationOptions>):ExprOf<MenuLocationRegistration> {
		return wordpresshx._internal.ThemeDeclaration.collectMenu(location, description, options);
	}
}

/** Compile-time marker for one collected `templates` entry. */
final class TemplateRegistration {
	/** The value every `Templates.of` call expands to; never emitted. */
	@:noCompletion public static final collected:TemplateRegistration = null;

	function new() {}
}

/**
	A template of a theme declared with `WordPress.theme`:

	```haxe
	templates: [
		Templates.of(Index, Listing.render),
		Templates.of(Single, Article.render),
		Templates.external(Page, "assets/templates/page.php"),
		Templates.of(NotFound, Missing.render)
	]
	```
**/
final class Templates {
	/**
		The template of one hierarchy slot. `render` is a public static
		function of the markup package that returns `ServerMarkup` and takes
		what its slot gives, as records whose fields name the values it reads:

		- a list template (`Index`, `Archive`, `FrontPage`, `Search`) takes
		  `posts:Array<Entry>`, the posts of the Loop, and optionally a second
		  record of the request's values, such as
		  `request:{final pagination:TemplateTagHtml;}`;
		- `Single` and `Page` take `post:Entry`, the current post (called once
		  for each post of the Loop), or `posts:Array<Entry>`;
		- `NotFound` takes `site:SiteInfo`, the site's values.

		The generated template runs WordPress's own Loop and reads only the
		fields the records declare. `TemplateSlot` lists each slot's file,
		what WordPress uses it for and the values it can read.
	**/
	public static macro function of(?slot:ExprOf<TemplateSlot>, ?render:ExprOf<haxe.Constraints.Function>):ExprOf<TemplateRegistration> {
		return wordpresshx._internal.ThemeDeclaration.collectTemplate(slot, render);
	}

	/**
		A template of one hierarchy slot that stays hand-written PHP, such as
		`Templates.external(Single, "assets/templates/single.php")` while a
		theme moves to Haxe one template at a time. `path` is a string literal:
		the path, from the project root, of a `.php` file in an asset root
		(`assets/` by default; `paths.assetRoots` in `wordpress-hx.json` lists
		them), each name with its exact letter case. wphx copies the file as it
		is into the theme as the slot's template, such as `single.php`, and
		never writes the file itself.

		Not checked for escaping: wphx checks only that the file parses
		(`php -l`); what it prints is the author's, as in any hand-written
		theme. It reads WordPress itself, with no typed record. It calls
		`get_header()` and `get_footer()` and writes `<main id="content">`
		itself, or the skip link goes nowhere. A slot has one template,
		generated or external.
	**/
	public static macro function external(?slot:ExprOf<TemplateSlot>, ?path:ExprOf<String>):ExprOf<TemplateRegistration> {
		return wordpresshx._internal.ThemeDeclaration.collectExternal(slot, path);
	}
}

/**
	A WordPress action. `Callback` is the native argument list that WordPress
	passes to listeners, written as a Haxe function type. `Hooks` holds the
	reviewed actions, `CoreHooks` the WordPress 7.0 actions generated from core
	docblocks; `Hook.declareAction` declares any other. The plugin runs its own
	actions with `fire`.
**/
abstract ActionHook<Callback>(String) {
	@:allow(wordpresshx.Hooks) @:allow(wordpresshx.CoreHooks) function new(name:String) {
		this = name;
	}

	/**
		Run this action of the plugin, as `do_action` does, so that other
		plugins can listen to it:

		```haxe
		public static final orderShipped:ActionHook<(orderId:Int, express:Bool) -> Void> = Hook.declareAction("my_shop_order_shipped");

		Shop.orderShipped.fire(order.id, true);
		```

		The arguments are those of the hook's contract, each of its type, and
		all of them: another number is the error `WPHX7124`. Only a hook of
		the plugin itself can be fired, one whose name starts with the
		plugin's slug in snake case, `my_shop_` for `my-shop`; another is the
		error `WPHX7125`. An exception that a callback throws reaches the
		code that fires, as in PHP. Where no WordPress runs, as in
		`wphx test`, nothing listens. Markup cannot fire a hook (`WPHX7706`).
	**/
	public macro function fire(self:Expr, arguments:Array<Expr>):Expr {
		return FireMacros.fire(self, arguments, false);
	}
}

/**
	A WordPress filter. The first parameter of `Callback` is the filtered value,
	the remaining parameters are the extra native arguments, and the return
	type is the filtered value type. `Hooks` holds the reviewed filters,
	`CoreHooks` the generated WordPress 7.0 filters; `Hook.declareFilter`
	declares any other. The plugin runs its own filters with `apply`.
**/
abstract FilterHook<Callback>(String) {
	@:allow(wordpresshx.Hooks) @:allow(wordpresshx.CoreHooks) function new(name:String) {
		this = name;
	}

	/**
		Pass a value through this filter of the plugin, as `apply_filters`
		does, so that other plugins can change it:

		```haxe
		public static final badge:FilterHook<(label:String, count:Int) -> String> = Hook.declareFilter("my_shop_badge");

		final label = Shop.badge.apply("New", 3);
		```

		The arguments are those of the hook's contract, the value first, and
		the result has the value's type. It is the value itself when nothing
		listens. What the last callback returned is checked: when it is not of
		the declared type, `apply` gives the value that you passed, and
		`_doing_it_wrong()` reports the filter when `WP_DEBUG` is on. An `Int`
		may come back as its decimal text, such as `"5"`. A text that comes
		back is text, not HTML: markup escapes it.

		The rules for the arguments, the hook and exceptions are those of
		`ActionHook.fire`.
	**/
	public macro function apply(self:Expr, arguments:Array<Expr>):Expr {
		return FireMacros.fire(self, arguments, true);
	}
}

/**
	A signed WordPress hook priority. Lower values run first; callbacks with the
	same priority run in registration order. The presets are conventions, not
	bounds: `Priority.of(-1000)` and plain `Int` literals are valid too.
**/
abstract Priority(Int) from Int {
	public static inline final Earliest:Priority = -100;
	public static inline final Default:Priority = 10;
	public static inline final Late:Priority = 100;

	public static inline function of(value:Int):Priority {
		return value;
	}
}

/**
	Reviewed WordPress 7.0 hook contracts. A hook is listed only after its
	kind, ordered arguments, and filtered value type were checked against the
	exact WordPress 7.0 source.
**/
final class Hooks {
	/**
		`do_action( 'init' )` in `wp-settings.php`. Fires once per request after
		WordPress, plugins, and the theme are loaded. Passes no arguments.
	**/
	public static final init:ActionHook<() -> Void> = new ActionHook("init");

	/**
		`apply_filters( 'the_title', $post_title, $post_id )` in
		`wp-includes/post-template.php` (`get_the_title`). Every WordPress 7.0
		caller passes the title string and an integer post ID.
	**/
	public static final theTitle:FilterHook<(title:String, postId:Int) -> String> = new FilterHook("the_title");

	/**
		`do_action( 'rest_api_init', $wp_rest_server )` in
		`wp-includes/rest-api.php` (`rest_get_server`). Fires once per request,
		when WordPress first creates its REST server, and passes that
		`WP_REST_Server`. `Rest` routes are registered on this action.
	**/
	public static final restApiInit:ActionHook<(server:RestServer) -> Void> = new ActionHook("rest_api_init");

	/**
		`do_action( 'admin_menu', '' )` in `wp-admin/includes/menu.php`. Fires
		in admin requests before WordPress builds the admin menu. Passes an
		empty context string.
	**/
	public static final adminMenu:ActionHook<(context:String) -> Void> = new ActionHook("admin_menu");

	/**
		`do_action( 'admin_init' )` in `wp-admin/admin.php`,
		`wp-admin/admin-ajax.php`, and `wp-admin/admin-post.php`. Fires at the
		start of those admin requests, after the user is authenticated. Passes
		no arguments.
	**/
	public static final adminInit:ActionHook<() -> Void> = new ActionHook("admin_init");

	/**
		The contracts above as data. The wphx plan reader expands this at its
		own compile time, so the macro and the reader share one table.
	**/
	public static macro function contracts():ExprOf<Array<HookContractRow>> {
		return WordPress.contractRows();
	}
}

/**
	One reviewed hook contract with native type names: `String`, `Int`, `Bool`,
	`Void`, or a WordPress class such as `WP_REST_Server`.
**/
typedef HookContractRow = {
	final name:String;
	final kind:String;
	final parameters:Array<String>;
	final result:String;
}

/** Compile-time marker for one collected hook registration. */
final class HookRegistration {
	/** The value every `Hook.action` and `Hook.filter` call expands to; never emitted. */
	@:noCompletion public static final collected:HookRegistration = null;

	function new() {}
}

/**
	Register a named public static Haxe method on a WordPress hook. List the
	registrations in `WordPress.plugin({hooks: [...]})`. WordPress receives
	`accepted_args` equal to the callback's parameter count, so a callback may
	accept a prefix of the hook's arguments.
**/
final class Hook {
	/**
		Run `callback` when WordPress fires the action `hook`:

		```haxe
		Hook.action(Hooks.init, Site.onInit)
		```

		`hook` is a field of `Hooks` or `CoreHooks`, or one that
		`Hook.declareAction` initializes. `callback` is a public static
		method that takes the action's arguments, or only the first ones,
		then optionally settings classes, and returns `Void`. Both are
		required: an entry without arguments is the error `WPHX7062`, and
		one without a callback `WPHX7121`; they are optional in the
		signature only, so that an editor can complete an entry that is
		still being typed. `priority` is an `Int` literal or a `Priority`
		constant, else the error `WPHX7103`; it is `Priority.Default`, 10,
		when left out.
	**/
	public static macro function action(?hook:ExprOf<ActionHook<haxe.Constraints.Function>>, ?callback:ExprOf<haxe.Constraints.Function>,
			?priority:ExprOf<Priority>):ExprOf<HookRegistration> {
		return WordPress.collectHook(false, hook, callback, priority);
	}

	/**
		Pass the value that WordPress filters with `hook` through `callback`:

		```haxe
		Hook.filter(Hooks.theTitle, Titles.decorate, Priority.Late)
		```

		`hook` is a field of `Hooks` or `CoreHooks`, or one that
		`Hook.declareFilter` initializes. `callback` is a public static
		method that takes the filtered value, then the filter's other
		arguments or only the first ones, then optionally settings classes,
		and returns the filtered value's type. Both are required: an entry
		without arguments is the error `WPHX7062`, and one without a callback
		`WPHX7121`; they are optional in the signature only, so that an
		editor can complete an entry that is still being typed. `priority` is
		an `Int` literal or a `Priority` constant, else the error `WPHX7103`;
		it is `Priority.Default`, 10, when left out.
	**/
	public static macro function filter(?hook:ExprOf<FilterHook<haxe.Constraints.Function>>, ?callback:ExprOf<haxe.Constraints.Function>,
			?priority:ExprOf<Priority>):ExprOf<HookRegistration> {
		return WordPress.collectHook(true, hook, callback, priority);
	}

	/**
		Declare the contract of an action that `Hooks` does not review: an
		action of another plugin, such as WooCommerce, a WordPress action not
		reviewed yet, or the plugin's own. The type of the static field it
		initializes is the contract: the arguments that `do_action` passes.

		```haxe
		public static final orderPaid:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("woocommerce_payment_complete");
		```

		Register callbacks on the field as on a reviewed action, with
		`Hook.action(Shop.orderPaid, Shop.onPaid)`. The contract is the
		author's word: nothing checks it against the code that fires the hook.
		So the generated adapter checks each argument's PHP type, as it does
		for every hook, and skips the callback when one differs.

		Each argument is a named `String`, `Int`, `Bool`, or, for a `WP_Post`,
		`HookPost`. A callback may take
		fewer arguments than the hook passes, so a contract may stop before an
		argument of another type. The name uses lowercase letters, digits, and
		underscores, in parts that a `/`, `-` or `.` may join, as in
		`acf/save_post`; WordPress's own hooks with such a name, such as
		`load-post.php`, cannot be declared. A hook that `Hooks` reviews cannot be declared, nor `all`,
		`doing_it_wrong_run`, or `doing_it_wrong_trigger_error`, which the
		adapter's own mismatch report fires. A WordPress 7.0 core hook is
		declared as its own kind; declaring one that `CoreHooks` covers
		replaces its contract in this plugin, with a compile warning. Two fields that declare one hook
		are refused where the second is registered in `WordPress.plugin`; a
		declaration that no registration uses is not compared with others.

		Declare a filter with `declareFilter`. WordPress runs actions and
		filters alike, and an action adapter returns nothing, so a filter
		declared here makes `apply_filters` return null.
	**/
	public static macro function declareAction(name:ExprOf<String>):Expr {
		return WordPress.declareHook(false, name);
	}

	/**
		Declare the contract of a filter that `Hooks` does not review, as
		`declareAction` does for an action. The first argument is the filtered
		value, which every callback returns, so the contract returns the type of
		its first argument, a `String`, an `Int` or a `Bool`. WooCommerce passes the price HTML and then the
		product object, which a callback cannot take in this profile, so this
		contract stops after the HTML:

		```haxe
		public static final priceHtml:FilterHook<(html:String) -> String> = Hook.declareFilter("woocommerce_get_price_html");
		```

		When the arguments that `apply_filters` passes do not have the declared
		types, the adapter returns the filtered value unchanged.
	**/
	public static macro function declareFilter(name:ExprOf<String>):Expr {
		return WordPress.declareHook(true, name);
	}
}

/**
	WordPress's `WP_REST_Server`. It types the `rest_api_init` contract; a Haxe
	callback cannot receive one in this profile.
**/
@:native("WP_REST_Server") extern final class RestServer {}

/**
	A WordPress capability, checked with `current_user_can()`. REST routes
	(`Permission.UserCan`) and settings pages use it.

	The constants are primitive capabilities that need no object ID. The
	roles named with each are the ones that `populate_roles()` in WordPress
	7.0 (`wp-admin/includes/schema.php`) gives it on a single site; a site or
	another plugin can change roles. A capability these constants do not
	list, such as one that another plugin adds, is written with `custom`.
**/
enum abstract Capability(String) to String {
	/** `read`: every role, subscribers included. */
	final Read = "read";

	/** `edit_posts`: contributors, authors, editors, and administrators. */
	final EditPosts = "edit_posts";

	/** `publish_posts`: authors, editors, and administrators. */
	final PublishPosts = "publish_posts";

	/** `upload_files`: authors, editors, and administrators. */
	final UploadFiles = "upload_files";

	/** `edit_others_posts`: editors and administrators. */
	final EditOthersPosts = "edit_others_posts";

	/** `edit_pages`: editors and administrators. */
	final EditPages = "edit_pages";

	/** `moderate_comments`: editors and administrators. */
	final ModerateComments = "moderate_comments";

	/** `manage_categories`: editors and administrators. */
	final ManageCategories = "manage_categories";

	/** `manage_options`: administrators. */
	final ManageOptions = "manage_options";

	/** `list_users`: administrators. */
	final ListUsers = "list_users";

	/** `edit_theme_options`: administrators. */
	final EditThemeOptions = "edit_theme_options";

	/** `activate_plugins`: administrators. */
	final ActivatePlugins = "activate_plugins";

	/**
		A capability that the constants above do not list, such as
		`Capability.custom("manage_recipes")` for a capability that the site
		or another plugin adds. The name is a literal of lowercase letters,
		digits, and underscores, which the macro that reads the capability
		checks. It refuses `exist`, which every user has, `do_not_allow`,
		which nobody has, and the meta capabilities that WordPress 7.0 checks
		for one object, such as `edit_post`, whose ID a route's permission
		check does not pass; a role, such as `editor`; and a name one letter
		away from a WordPress capability that needs no object, such as
		`manage_option`.

		Until something gives the capability to a role or a user, nobody has
		it, administrators included. Only a network's super admin on a
		multisite has every capability, so test with an ordinary
		administrator. WordPressHx cannot add it to a role yet: the plugin
		that owns the capability does, or a role editor plugin, or once
		`wp cap add administrator manage_recipes`.
	**/
	public static function custom(name:String):Capability {
		return new Capability(name);
	}

	function new(name:String) {
		this = name;
	}
}

/**
	Who may call a REST route. WordPress requires every route to decide, so a
	route without a permission does not compile.
**/
enum Permission {
	/**
		Anyone, including visitors who are not logged in. This generates
		`'permission_callback' => '__return_true'`, which WordPress documents for
		routes that are intended to be public.
	**/
	Public;

	/**
		Only users who have this capability, such as `UserCan(EditPosts)`:
		the generated `permission_callback` returns
		`current_user_can( 'edit_posts' )`. When the check fails, WordPress
		answers 401 to visitors who are not logged in and 403 to logged-in
		users.
	**/
	UserCan(capability:Capability);
}

/** What a `Rest` route call takes after the handler, such as `{ability: {...}}`. */
typedef RouteOptions = {
	/**
		Makes the route a WordPress ability too: a named action that other
		plugins, tools and AI agents find and call through WordPress's
		Abilities API.

		```haxe
		Rest.get("/todos/{id}", UserCan(EditPosts), Todos.show, {ability: {
			name: "find-todo",
			label: "Find a todo",
			description: "Returns the title of the todo with this id, and whether it is done."
		}})
		```

		The generated plugin calls `wp_register_ability()` with the route's
		own input, answer and permission. Nobody outside PHP can call the
		ability until `showInRest` or `showInMcp` is true.
	**/
	@:optional final ability:AbilityOptions;
}

/** What the `ability` of a route holds; the route gives the rest. */
typedef AbilityOptions = {
	/** A verb and a noun, such as `"find-todo"`: lowercase words joined by hyphens. WordPress knows the ability as the plugin's slug, `/` and this name. */
	final name:String;

	/** A short name for people, such as `"Find a todo"`: a literal, which the plugin translates. */
	final label:String;

	/** What the ability does, what its inputs mean and when to call it, for the agent that chooses: a literal, which the plugin translates. */
	final description:String;

	/** Whether WordPress lists and runs the ability at `/wp-json/wp-abilities/v1`; `false` by default. A `Public` route may not set it. */
	@:optional final showInRest:Bool;

	/** Whether the MCP Adapter plugin offers the ability to agents; `false` by default. A `Public` route may not set it. */
	@:optional final showInMcp:Bool;

	/** Whether a write may change or delete what is there. Without it, WordPress is told nothing. */
	@:optional final destructive:Bool;

	/** Whether a second call with the same input changes nothing more. Without it, WordPress is told nothing. */
	@:optional final idempotent:Bool;
}

/** Compile-time marker for one collected REST route. */
final class RestRoute {
	/** The value every `Rest` route call expands to; never emitted. */
	@:noCompletion public static final collected:RestRoute = null;

	function new() {}
}

/**
	Register a WordPress REST route served by a named public static Haxe
	method. List the routes in `WordPress.plugin({routes: [...]})`.
**/
final class Rest {
	/**
		A `GET` route (`WP_REST_Server::READABLE`): its path, who may call it,
		and the public static method that serves it.

		```haxe
		Rest.get("/todos/{id}", UserCan(EditPosts), Todos.show) // show(id:Int):Todo
		```

		The route answers at `/wp-json/<restNamespace>/todos/<id>`; see
		`PluginOptions.restNamespace`. Each `{name}` in the path is a path
		value that WordPress passes to the handler parameter of the same name,
		and each handler parameter before the settings needs one. The
		parameter's type gives the pattern: `Int` matches digits (`\d+`), and
		`String` matches one path segment, any characters except `/`
		(`[^/]+`). WordPress checks an `Int` against the signed 32-bit range
		before the permission and the handler run, and answers 400 when it
		does not fit. For another pattern, write it after a colon, as a PCRE
		that WordPress matches without regard to case, such as
		`"/greetings/{name:[a-z-]+}"`; it must close every group it opens and
		may not name one. Text outside the braces is literal: it may use
		letters, digits, `/`, `-`, `_`, `.`, and `~`.

		WordPress calls the first route that matches a request, so a route
		that an earlier route matches entirely is a compile error, such as
		`"/todos/latest"` after `"/todos/{name}"`; declare it first. Routes
		with a pattern of their own are not compared.

		The handler of a route of any method may take the query string's
		values as a parameter named `query`, after its path values and before
		a `body`: a record such as
		`typedef TodoSearch = {final text:String; @:default(1) final page:Int; final ?done:Bool;}`.
		A field is a `String`, an `Int`, a `Bool`, or an enum abstract over
		`String` or `Int`. A field without `?` must be sent; a `?` field may
		be left out and reads as null; a field with `@:default(value)`, a
		literal of its type or the name of an enum abstract's constant, reads
		that value when it is left out. The route registers each field as an
		`args` entry, so WordPress converts `?page=2` to the `Int` 2 and
		answers 400 for a value that is missing or of another type, naming
		it, before the permission check and the handler run. WordPress's
		rules apply: `5.0` and `1e1` are integers, `TRUE` is a boolean, and
		an empty `?page=` or `?force=` is a 400. The query key is the field's
		name exactly: `final per_page:Int` reads `?per_page=20`. A field may
		not have the name of a path value, a body field, `rest_route`, or a
		name that starts with `_`, which WordPress reads itself.

		The handler returns a record of `String`, `Int`, and `Bool` fields,
		which WordPress sends as a JSON object with status 200. A handler that
		returns `Null<Record>` may return null; the route then answers 404
		with the error code `wordpresshx_not_found`.

		The path, the permission and the handler are all required: a call
		without arguments is the error `WPHX7062`, one without a permission
		`WPHX7202`, and one without a handler `WPHX7203`. They are optional
		in the signature only, so that an editor can complete a route that is
		still being typed.
	**/
	public static macro function get(?path:ExprOf<String>, ?permission:ExprOf<Permission>, ?handler:ExprOf<haxe.Constraints.Function>,
			?options:ExprOf<RouteOptions>):ExprOf<RestRoute> {
		return WordPress.collectRoute(RouteGet, path, permission, handler, options);
	}

	/**
		A `POST` route (`WP_REST_Server::CREATABLE`), declared as `get`
		declares a route: its path, who may call it, and the public static
		method that serves it.

		```haxe
		Rest.post("/todos", UserCan(EditPosts), Todos.create) // create(body:NewTodo):Todo
		```

		The handler of a `POST`, `PUT`, `PATCH`, or `DELETE` route may take
		the request's JSON body as a parameter named `body`, after its path
		values and its `query`: a record of the fields that the request sends, such as
		`typedef NewTodo = {final title:String; final ?note:String;}`. A field
		holds a `String`, an `Int`, a `Bool`, an enum abstract over `String`
		or `Int`, a record, or an `Array` of these, as an answer does. A field
		of the body record itself that is written `?name:T` may be left out
		or sent as null, and the handler then reads null; every other field
		must be sent, with its type. A field may not have the name of a path
		value, since WordPress would check it against that value's schema.

		The generated PHP decodes the body before the handler runs and
		answers 400 when it does not match: `rest_invalid_json` when the
		request has no JSON object as its body (it must send
		`Content-Type: application/json`), `rest_missing_callback_param` that
		names the fields it leaves out, and `rest_invalid_param` that names
		a field the record does not declare or a field whose value has
		another type at any depth. A JSON number with a fraction, such as
		`1.0`, is not an `Int`.

		WordPress checks the permission for every method. A browser request
		of a logged-in user must carry the REST nonce, as `apiFetch` sends
		it in the `X-WP-Nonce` header: without one, WordPress treats the
		request as a visitor's, so a `UserCan` route answers 401, and with an
		invalid one it answers 403. Every route needs `Public` or `UserCan`
		written in the call; a `Public` route accepts writes from anyone.

		Two routes with one path and different methods are separate routes,
		as WordPress keeps them; two with one path and one method are a
		compile error.
	**/
	public static macro function post(?path:ExprOf<String>, ?permission:ExprOf<Permission>, ?handler:ExprOf<haxe.Constraints.Function>,
			?options:ExprOf<RouteOptions>):ExprOf<RestRoute> {
		return WordPress.collectRoute(RoutePost, path, permission, handler, options);
	}

	/**
		A `PUT` route: WordPress calls it only for a `PUT` request. It is
		declared as `post` declares a route, and its handler may take a JSON
		`body` by the rules of `post`.

		```haxe
		Rest.put("/todos/{id}", UserCan(EditPosts), Todos.replace) // replace(id:Int, body:NewTodo):Todo
		```
	**/
	public static macro function put(?path:ExprOf<String>, ?permission:ExprOf<Permission>, ?handler:ExprOf<haxe.Constraints.Function>,
			?options:ExprOf<RouteOptions>):ExprOf<RestRoute> {
		return WordPress.collectRoute(RoutePut, path, permission, handler, options);
	}

	/**
		A `PATCH` route: WordPress calls it only for a `PATCH` request. It is
		declared as `post` declares a route, and its handler may take a JSON
		`body` by the rules of `post`, whose `?` fields the request may leave
		out.

		```haxe
		Rest.patch("/todos/{id}", UserCan(EditPosts), Todos.update) // update(id:Int, body:TodoChanges):Todo
		```
	**/
	public static macro function patch(?path:ExprOf<String>, ?permission:ExprOf<Permission>, ?handler:ExprOf<haxe.Constraints.Function>,
			?options:ExprOf<RouteOptions>):ExprOf<RestRoute> {
		return WordPress.collectRoute(RoutePatch, path, permission, handler, options);
	}

	/**
		A `DELETE` route (`WP_REST_Server::DELETABLE`). It is declared as
		`post` declares a route, and its handler may take a JSON `body` by
		the rules of `post`.

		```haxe
		Rest.delete("/todos/{id}", UserCan(EditPosts), Todos.remove) // remove(id:Int, query:RemoveOptions):Todo
		typedef RemoveOptions = {@:default(false) final force:Bool;}  // DELETE /todos/7?force=true
		```

		Options of a `DELETE`, such as `force`, are query values: a `body`
		would need a JSON object in every request.
	**/
	public static macro function delete(?path:ExprOf<String>, ?permission:ExprOf<Permission>, ?handler:ExprOf<haxe.Constraints.Function>,
			?options:ExprOf<RouteOptions>):ExprOf<RestRoute> {
		return WordPress.collectRoute(RouteDelete, path, permission, handler, options);
	}

	/**
		In an edit view, a sidebar or another component of the editor package:
		the state of a request to the plugin's own route, named by the
		handler that serves it. It is a React hook, so call it at the top of
		the component, not in a condition, a loop or a callback.

		```haxe
		return switch Rest.use(Recipes.find, {id: attributes.id}) {
			case Loading: <p>Loading</p>;
			case Failed(error): <p>{error.message}</p>;
			case Loaded(null): <p>There is no such recipe.</p>;
			case Loaded(recipe): <p>{recipe.title}</p>;
		}
		```

		`params` holds the path values and the fields of the handler's
		`query` and `body` in one record. A field that is optional there, or
		has a `@:default`, may be left out. The answer has the type that the
		handler returns; null is the 404 of a handler that returns `Null`.

		The request is sent again when a value changes, and only then. The
		state is `Loading` until the answer for the new values comes: a late
		answer for earlier ones, or for a view that is gone, is dropped. With
		null in place of `params`, nothing is sent and the state stays
		`Loading`: `Rest.use(Recipes.find, id == 0 ? null : {id: id})`.

		Use it for reading. For a write, or anything that an event starts,
		use `call`.
	**/
	public static macro function use(?handler:ExprOf<haxe.Constraints.Function>, ?params:Expr):Expr {
		return RestCallMacros.request("use", handler, params);
	}

	/**
		In an event handler of the editor package: one request to the
		plugin's own route, such as a write, with the types of `use`.

		```haxe
		Rest.call(Recipes.rename, {id: 7, title: title}).then(recipe -> saved.set(recipe.title), error -> failed.set(error.message))
		```

		`then` gives a promise of what the function returned. A call whose
		answer nobody takes does not compile.

		It sends one request each time it runs, so do not call it while a
		component renders. The request carries the logged-in user's nonce,
		and the route's permission decides.
	**/
	public static macro function call(?handler:ExprOf<haxe.Constraints.Function>, ?params:Expr):Expr {
		return RestCallMacros.request("call", handler, params);
	}
}

/**
	The WordPress capability that a settings page requires. Every settings
	page requires `ManageOptions`; the type names the reviewed set.

	`options.php`, which saves every settings page, checks `manage_options`
	unless the `option_page_capability_<group>` filter changes it. Only
	`Capability.ManageOptions` is admitted, so the two checks agree; another
	capability needs that filter, generated beside its page. It is the
	`Capability` type that REST routes use, under the name settings pages
	had before routes shared it.
**/
typedef SettingsCapability = Capability;

/** Compile-time marker for one collected settings page. */
final class SettingsPageRegistration {
	/** The value every `SettingsPage.of` call expands to; never emitted. */
	@:noCompletion public static final collected:SettingsPageRegistration = null;

	function new() {}
}

/**
	An admin page under the WordPress Settings menu whose settings are the
	fields of a settings class. List it in `WordPress.plugin({settings: [...]})`.

	The generated plugin registers the page with `add_options_page` on
	`admin_menu`, its settings with `register_setting` on `init` (so the
	sanitize callback and the default apply in every request, as for core's
	own settings), and its section and fields with `add_settings_section` and
	`add_settings_field` on `admin_init`. The page is the standard Settings
	API form: `settings_fields` writes the settings group and its nonce, and
	WordPress `options.php` checks the capability and the nonce before it
	saves.
**/
final class SettingsPage {
	/**
		Declare one settings page from a settings class:

		```haxe
		@:structInit final class CardSettings {
			@:label("Card footer") public final footer = "";
			@:label("Show cooking time") public final showTime = true;
		}

		SettingsPage.of(CardSettings, {sanitize: {footer: Kitchen.cleanFooter}, intro: CardIntro.render})
		```

		A settings class is a `final` `@:structInit` class whose fields are
		the settings, each `public final`, `String` (a text field) or `Bool`
		(a checkbox), with a constant initializer, its default. It extends
		and implements nothing and has no type parameters, static members,
		constructor, or methods; it is the only type of its module, outside
		the markup and editor packages.

		- The option of a field is the option prefix (the plugin slug with
		  underscores, then `_`) and the field in snake case: `showTime` of
		  `recipe-cards` is `recipe_cards_show_time`. A field name uses
		  letters only and never two capitals in a row (`showUrl`, not
		  `showURL`). `@:option("recipe_cards_card_footer")` names the option
		  instead, for example to keep a stored option when the field is
		  renamed: renaming a field without it starts a new, empty option.
		- The label is `@:label("...")`, or the field name in words
		  (`showTime` reads "Show time").
		- The page slug, which is also the settings group, is the plugin slug
		  for the first page listed, and the plugin slug followed by the class
		  name without a final `Settings` for a later one (`AdvancedSettings`
		  gives `recipe-cards-advanced`).
		- The capability is `manage_options`.

		The options object is optional:

		- `title`: the page heading, browser title, and Settings menu entry;
		  the plugin name by default.
		- `sanitize`: an object that names, for some fields, the public static
		  method WordPress calls before it stores a value, `(value:T) -> T`
		  with `T` the field's type. A field without one stores the submitted
		  value as it is: the text that `options.php` trimmed, or the
		  checkbox's state. Either way the value must have the field's type;
		  another one keeps the stored value and reports a settings error.
		  WordPress can call the method more than once for one save, so
		  applying it to its own result must give the same value.
		- `intro`: server HXX that the page prints between its heading and
		  its form, a public static function of the markup package
		  (`<entry package>.markup`) that takes the settings class and returns
		  `ServerMarkup`.

		To read the settings, give a hook callback, a route handler, a
		dynamic block's render function, or an intro a parameter of the
		settings class, after the values WordPress passes to it:

		```haxe
		public static function render(dish:String, minutes:Int, settings:CardSettings):ServerMarkup
		```

		The generated adapter builds the value from each setting's stored
		value as the field shows it: a stored value of the wrong PHP type, or
		an option never saved, reads as the field's default. It reads every
		option of the page on each call; WordPress loads registered options
		with the others, so for a hook that fires very often take only the
		settings it needs.

		`settings` is required: a call without it is the error `WPHX7062`.
		It is optional in the signature only, so that an editor can complete
		an entry that is still being typed.
	**/
	public static macro function of(?settings:Expr, ?options:Expr):ExprOf<SettingsPageRegistration> {
		return WordPress.collectSettingsPage(settings, options);
	}

	/**
		The URL of the settings page of a settings class that `settings` of
		`WordPress.plugin` lists, for a link in the markup package:

		```haxe
		// markup/SyncNotice.hx
		import wordpresshx.WordPress.SettingsPage;

		return <span>Add an API key. <a href={SettingsPage.url(SyncSettings)}>Open the settings</a></span>;
		```

		The result is a `ValidatedUrl`, which an `href` takes. The generated
		PHP calls WordPress's `admin_url()` with the page's path,
		`options-general.php?page=<slug>`, where `<slug>` is the page slug
		that the registration uses, so the link follows the slug and works on
		a site served from a subdirectory.

		If an `admin_url` filter returns a text that is no safe
		link, such as `javascript:` or `//host`, the link is `href=""` and opens the current page. The
		generated PHP checks the URL when the page is made, and `esc_url`
		still escapes it.

		The link does not check that the viewer may open the screen (a
		settings page needs `manage_options`). Write it where they can, such
		as in a notice with `capability: ManageOptions`.

		It is written in the markup package, where server HXX writes the
		link: anywhere else it is the error `WPHX7703`. The class is written
		by its name (`WPHX7050`), and must be listed in `settings`
		(`WPHX7327`), which the compile of the markup package checks.
	**/
	public static macro function url(?settings:Expr):Expr {
		return wordpresshx._internal.AdminUrlMacros.settingsPage(settings);
	}
}

/** Compile-time marker for one collected admin notice. */
final class AdminNoticeRegistration {
	/** The value every `AdminNotice.of` call expands to; never emitted. */
	@:noCompletion public static final collected:AdminNoticeRegistration = null;

	function new() {}
}

/**
	An admin notice: a message at the top of an admin screen, in WordPress's
	own notice markup. List it in `WordPress.plugin({notices: [...]})`.

	The generated plugin adds one method per notice to the `admin_notices`
	action, which WordPress fires on every screen of a site's admin. The
	method checks the notice's capability and screen, calls the notice's
	message function, and when the message is not empty prints it with
	`wp_admin_notice()`, which writes core's markup around it, such as
	`<div id="greeting-settings-greeting-notice" class="notice notice-warning is-dismissible"><p>...</p></div>`,
	and passes the whole notice through `wp_kses_post`.
**/
final class AdminNotice {
	/**
		Declare one admin notice from its message function:

		```haxe
		AdminNotice.of(Sync.missingKey, {type: Warning, capability: ManageOptions, screens: [Dashboard, Plugins, SyncSettings]})
		```

		The message function is a public static function that takes nothing,
		or settings classes of the plugin, and returns the message. An empty
		message shows no notice, so the function is also the notice's
		condition:

		- outside the markup package it returns `String`, plain text, which
		  the notice escapes with `esc_html`; `""` (or null) shows nothing;
		- in the markup package (`<entry package>.markup`) it returns
		  `ServerMarkup`, server HXX that may hold a link or emphasis; the
		  notice puts it in a paragraph, so it is inline markup, such as one
		  `<span>`, without a `<p>` or `<div>` of its own (which is not
		  checked yet); `Markup.empty()` shows nothing.

		```haxe
		public static function missingKey(settings:SyncSettings):String {
			return settings.apiKey == "" ? tr("Add an API key to start syncing.") : "";
		}

		// In the markup package.
		public static function connected(settings:SyncSettings):ServerMarkup {
			if (settings.account == "") {
				return Markup.empty();
			} else {
				return <span>Connected as <strong>{settings.account}</strong>. <a href="https://example.com/docs/sync">Setup guide</a></span>;
			}
		}
		```

		A string is never printed as HTML: text is escaped, and only server
		HXX, which escapes every value, is printed as markup.

		The options object is optional:

		- `type`: a `NoticeType` constant, `Success`, `Info`, `Warning` or
		  `Error`, which gives the notice its color; `Info` by default.
		- `dismissible`: `true` gives the notice WordPress's dismiss button;
		  `false` by default. The button only hides the notice on the page
		  where it is pressed: WordPress remembers nothing, and the notice
		  shows again on the next screen that shows it while its function
		  returns a message.
		- `capability`: a `Capability` that a user needs to see the notice,
		  such as `ManageOptions`; by default every user who can open the
		  screen sees it.
		- `screens`: the screens that show the notice, each `Dashboard`,
		  `Plugins` (`AdminScreen`), or a settings class of the plugin, which
		  names its settings page; by default every screen of a site's admin.

		The notice's HTML id is the plugin slug and the function's name in
		lowercase words joined by hyphens: `missingKey` of `sync-board` is
		`sync-board-missing-key`.

		The message function is required: a call without it is the error
		`WPHX7062`. It is optional in the signature only, so that an editor
		can complete an entry that is still being typed.
	**/
	public static macro function of(?message:ExprOf<haxe.Constraints.Function>, ?options:Expr):ExprOf<AdminNoticeRegistration> {
		return WordPress.collectNotice(message, options);
	}
}

/** Compile-time marker for one collected admin page. */
final class AdminPageRegistration {
	/** The value every `AdminPage.of` call expands to; never emitted. */
	@:noCompletion public static final collected:AdminPageRegistration = null;

	function new() {}
}

/**
	A page of the WordPress admin whose body is server HXX, with forms that
	run typed Haxe functions. List it in `WordPress.plugin({adminPages: [...]})`.
	For a page of options that WordPress stores, use `SettingsPage`.

	The generated plugin adds the page to the Tools menu with
	`add_management_page()` and prints WordPress's own markup around the
	body: `<div class="wrap"><h1>...</h1>`.
**/
final class AdminPage {
	/**
		Declare one admin page from its body, a function of the markup package:

		```haxe
		AdminPage.of(TaskPage.render, {capability: EditOthersPosts, load: Tasks.open, actions: [Tasks.reschedule]})

		// markup/TaskPage.hx
		public static function render(tasks:Array<TaskRow>):ServerMarkup

		// Tasks.hx
		public static function open():Array<TaskRow>
		public static function reschedule(form:Reschedule):ActionResult
		```

		- `capability` (required): who may open the page and run its actions.
		  The generated PHP checks it for both.
		- `load`: the function that reads what the page shows. It takes
		  nothing, or settings classes of the plugin, and returns a record,
		  an `Array` of records or an `Array<String>`, which the body takes
		  first. The body may take settings classes after it.
		- `actions`: the functions that the page's forms run. Each takes a
		  form class, a `final` `@:structInit` class with one `public final`
		  field for each value the form sends, then optionally settings
		  classes, and returns an `ActionResult`, the notice that the page then
		  shows. The markup writes the form with `AdminPage.action`. A field is
		  a `String`, an `Int`, a `Bool`, or the post that the form is about.
		  For an action that needs a capability besides the page's, write
		  `{run: Tasks.archive, capability: ManageOptions}`.
		- `title`: the heading, browser title and menu entry; the words of
		  the body's class name by default, so `TaskPage` is titled "Task page".

		The page's slug is the plugin slug and the class name in lowercase
		words: `TaskPage` of `task-board` is `tools.php?page=task-board-task-page`.

		The page's capability does not say which posts a user may change, so
		give a form that names a post a field of the type `PostOf`:

		```haxe
		@:structInit final class Reschedule {
			public final task:PostOf<Task>;
			public final due:String;
		}
		```

		The form sends the post's ID. The action runs only when that post
		exists, is a `Task`, and may be edited by the user (`edit_post`), and
		gets the post as `Posts.find` reads it. An `Int` field is only a
		number: nothing checks what it stands for.

		The body is required: a call without it is the error `WPHX7062`. It is
		optional in the signature only, so that an editor can complete an
		entry that is still being typed.
	**/
	public static macro function of(?body:ExprOf<haxe.Constraints.Function>, ?options:Expr):ExprOf<AdminPageRegistration> {
		return wordpresshx._internal.AdminPageMacros.of(body, options);
	}

	/**
		The target of the form that sends a form class, in the markup package:

		```haxe
		return <form action={AdminPage.action(Reschedule)}>
			<input type="hidden" name="task" value={task.id}/>
			<input type="text" name="due" value={task.due} aria-label="Due date"/>
			<button class="button">Save</button>
		</form>;
		```

		Server HXX writes the URL, `method="post"`, the action's name and its
		nonce, and checks that the form has one control for each field of the
		class. When the form is sent, the generated PHP checks the nonce, the
		capabilities, the type of every value and each post of a `PostOf`
		field, calls the action, and redirects to the page.
	**/
	public static macro function action(?form:Expr):Expr {
		return wordpresshx._internal.AdminPageMacros.target(form);
	}
}

/** Compile-time marker for one collected post type. */
final class PostTypeRegistration {
	/** The value every `PostTypes.of` call expands to; never emitted. */
	@:noCompletion public static final collected:PostTypeRegistration = null;

	function new() {}
}

/**
	Custom post types, declared in Haxe. List each in
	`WordPress.plugin({postTypes: [...]})`.

	The generated plugin registers each type with `register_post_type` on
	`init`, public, in the REST API and the block editor, with the
	capabilities of posts (`edit_post` and the others), and each of its post
	meta with `register_post_meta` for that type. With
	`hiddenFromVisitors: true` the type has no pages instead. It flushes the rewrite
	rules when the plugin is activated and deactivated, so the type's URLs
	work at once.
**/
final class PostTypes {
	/**
		Declare one post type from a post type class:

		```haxe
		@:structInit final class Task {
			@:label("Due date") public final due = "";
			public final done = false;
			public final estimate = 1;
		}

		PostTypes.of(Task, {plural: "Tasks", supports: [Title, Editor], sanitize: {due: Tasks.cleanDue}, auth: {estimate: ManageOptions}})
		```

		A post type class is a `final` `@:structInit` class whose fields are
		the type's post meta, each `public final`, `String`, `Int`, `Bool` or
		an enum abstract over `String`, whose constants are all it may hold,
		with a constant initializer, its default: the value of a post that
		has none stored. It may have no fields. It extends and implements
		nothing and has no type parameters, static members, constructor, or
		methods, outside the markup and editor packages. Its name is letters
		only, with no two capitals in a row (`RecipeCard`, not `FAQItem`).

		- The post type name is the plugin's option prefix and the class name
		  in snake case: `Task` of the plugin `task-board` is
		  `task_board_task`. WordPress allows 20 characters; `name` names
		  another one. WordPress stores the name in every post, so renaming
		  the class, or the plugin slug, hides the existing posts; set `name`
		  to keep the old one.
		- The URL slug of its posts and archive is the class name in kebab
		  case: `/task/` for `Task`, `/recipe-card/` for `RecipeCard`. All
		  plugins of a site share these URLs: when two have a type `Notice`,
		  WordPress shows the posts of one of them only. `urlSlug` gives
		  another one.
		- The meta key of a field is `_`, the option prefix and the field in
		  snake case: `_task_board_due`. The `_` makes it a protected key,
		  which the Custom Fields box does not show: that box stores any
		  text, whatever the field's type. `@:key("due_date")` names another
		  key, for example one that posts already have.
		- The label of a field is `@:label("...")`, or the field name in
		  words.

		The options object is optional:

		- `name`: the post type name, such as `"rcp_ingredient"`.
		- `urlSlug`: the start of the URLs of its posts and archive, in place
		  of the class name: `/front-desk-notices/` for
		  `PostTypes.of(Notice, {urlSlug: "front-desk-notices"})`. Lowercase
		  words and digits joined by hyphens. An update that changes it, or
		  the class name, needs Settings > Permalinks to be saved on each site.
		- `singular` and `plural`: the names of one post and of several,
		  from which every label of the type is made ("Add Task", "No tasks
		  found."); the class name in words, and that with `s`, by default.
		- `supports`: the editor features, `PostTypeSupport` constants;
		  `[Title, Editor]` by default, and none for `[]`. `CustomFields` is
		  added when the type has meta.
		- `hierarchical`: whether a post may have a parent, as pages do;
		  `false` by default. The editor offers a parent with `PageAttributes`.
		- `hasArchive`: whether the type has an archive page at its URL
		  slug; `false` by default: without it, only single posts have URLs.
		- `hiddenFromVisitors`: `true` for posts that are not for the
		  site's visitors, such as the messages or bookings that they send:
		  `PostTypes.of(Message, {hiddenFromVisitors: true})`. No post has a
		  page, and WordPress leaves the type out of the site's search,
		  feeds, sitemaps and REST API. In wp-admin only a user who may edit
		  the posts of others (`edit_others_posts`), an editor or an
		  administrator, sees and changes the posts, in the classic
		  editor, since the block editor needs the REST API. Your own code reads
		  them with `Posts`: `Posts.find` and `Posts.list` give a post of any
		  status, also a `Publish`ed one, only to its author and to who may
		  edit it. A visitor's request stores one with
		  `Posts.createWithoutPermissionCheck`. The posts have no `link` (`WPHX7932`). `false` by default.
		- `menuIcon`: a Dashicons icon of the admin menu entry without
		  `dashicons-`, such as `"list-view"`.
		- `sanitize`: an object that names, for some fields, the public static
		  method WordPress calls before it stores a value, `(value:T) -> T`
		  with `T` the field's type. WordPress may call it more than once for
		  one write, and a stored value saved again passes through it again,
		  so it must give the same result for the same value and for its own
		  result.
		- `auth`: an object that names, for some fields, a `Capability` that
		  a user also needs to write the value.

		Every meta value is registered with a generated sanitize callback,
		also for a field without a Haxe one. A value of the field's type goes
		through the Haxe method, or is stored as it is; an `Int` method's
		result must be within Haxe's range too. The canonical text form of an
		`Int` (`"5"`) and the stored forms of a `Bool` (`"1"`, `""`, `"0"`,
		`1`, `0`) count as that type, so meta that other code copies or
		imports keeps its value; a `Bool` is stored as `"1"` or `"0"`. A value
		of another type is stored as the field's default, and
		`_doing_it_wrong()` reports it.

		Every meta value is registered with a generated auth callback: by
		default a user may add, change, or delete it only when the user may
		edit the post (`edit_post`) and has the field's `auth` capability.
		The REST API asks it before it writes or deletes meta, except for a
		value that would store what the stored row holds. For a field in
		`auth`, a REST update also leaves out a value that the user may not
		write and that would store the default of a post without a row, so a
		client that sends every meta value it read, as the block editor does,
		may save, unless the field's sanitize method changes the default;
		nothing is stored for it. `update_post_meta` and the other meta
		functions write without asking it, as in any WordPress plugin.

		Every meta value is in the type's REST API with the schema of its
		type, so anyone who may read a post may read its meta. That of a type
		with `hiddenFromVisitors` is not.

		The post type class is required: a call without it is the error
		`WPHX7062`. It is optional in the signature only, so that an editor
		can complete an entry that is still being typed.
	**/
	public static macro function of(?postType:Expr, ?options:Expr):ExprOf<PostTypeRegistration> {
		return WordPress.collectPostType(postType, options);
	}

	/**
		The action that WordPress fires after it saves a post of one post
		type, `save_post_<name>`, for `Hook.action`:

		```haxe
		hooks: [Hook.action(PostTypes.saved(Task), Tasks.onSave)] // onSave(postId:Int):Void
		```

		The post type is a post type class that `postTypes` of
		`WordPress.plugin` declares, or `Post` or `Page`. WordPress passes the
		post ID, the post, and whether the save updated an existing post; the
		callback takes the post ID, and may take that flag too:
		`onSave(postId:Int, update:Bool)`, false when the save created the
		post. WordPress also fires it for an auto-draft, and for an autosave
		that updates its author's own draft; an autosave of a published post
		is a revision, which fires `save_post_revision` instead. It runs for
		every save: `wp_insert_post` and `wp_update_post` from PHP, the REST
		API and the block editor.

		In a save through the REST API, which the block editor uses,
		WordPress fires it before it writes the request's terms and meta, so
		the callback reads those as they were before the save. `restSaved`
		runs after them. The block editor's Add New creates an auto-draft at
		once, which fires this with `update` false, so the editor's first
		save is an update; read the post's status to act when it is first
		published. `Posts.find` reads as the current user, so here it gives
		null for an auto-draft, a trashed post, or a draft saved by cron or
		WP-CLI.

		The flag of `restSaved`, `creating`, means the opposite of `update`;
		a callback here that names its flag `creating` is the error
		`WPHX7123`.

		For code that should run after every save, from PHP or REST, with
		the terms and meta written, use `afterSave`.

		It names a hook only as the hook of `Hook.action`: anywhere else it is
		the error `WPHX7025`.
	**/
	public static macro function saved(?postType:Expr):ExprOf<ActionHook<(postId:Int, update:Bool) -> Void>> {
		return WordPress.postTypeSavedHook(postType);
	}

	/**
		The action that the core REST API fires after it saves a post of one
		post type and has written the request's terms and meta,
		`rest_after_insert_<name>`, for `Hook.action`:

		```haxe
		hooks: [Hook.action(PostTypes.restSaved(Task), Tasks.onRestSave)] // onRestSave(postId:Int, creating:Bool):Void
		```

		It runs only for a create or update through the REST posts endpoint,
		which the block editor uses to save a post: not for `wp_insert_post`
		or `wp_update_post` from PHP, such as an import, the classic editor,
		Quick Edit or another plugin's code, and not for the block editor's
		autosaves, for all of which only `saved` runs. In a REST save, `saved`
		runs first, before the terms and meta are written, and then this, so
		a callback here reads the post's new terms and meta, such as with
		`Posts.find` and `Terms.forPost`. A REST save that fails on its terms
		or meta answers with the error and does not run this.

		The post type is a post type class that `postTypes` of
		`WordPress.plugin` declares, or `Post` or `Page`. WordPress passes the
		`WP_Post`, the `WP_REST_Request` and whether the request created the
		post; the callback takes the post's ID, read from the `WP_Post`, and
		may take that flag too: `onRestSave(postId:Int, creating:Bool)`, true
		for a create (`POST` to the collection) and false for an update, the
		opposite of `saved`'s `update`, as in WordPress; a flag named `update`
		here is the error `WPHX7123`.

		For code that should run after every save, also from PHP, use
		`afterSave`. No REST request saves a post type with
		`hiddenFromVisitors`, so naming one here is the error `WPHX7933`.

		It names a hook only as the hook of `Hook.action`: anywhere else it is
		the error `WPHX7025`.
	**/
	public static macro function restSaved(?postType:Expr):ExprOf<ActionHook<(postId:Int, creating:Bool) -> Void>> {
		return WordPress.postTypeRestSavedHook(postType);
	}

	/**
		The action that WordPress fires after it saves a post and has written
		its terms and meta, `wp_after_insert_post`, for the posts of one post
		type, for `Hook.action`. Use it for code that runs "on save":

		```haxe
		hooks: [Hook.action(PostTypes.afterSave(Task), Tasks.onSave)] // onSave(postId:Int, update:Bool):Void
		```

		It runs once for every save, from PHP (`wp_insert_post`,
		`wp_update_post`, `wp_publish_post`, so also an import, the classic
		editor, Quick Edit, a scheduled post when it is published, and moving
		a post to the trash and back) and through the REST API and the block
		editor, after the post's terms and meta are written: a callback reads
		the saved post, its meta and its terms, such as with `Posts.find` and
		`Terms.forPost`. In a REST save it runs after `restSaved`. It also runs
		for the auto-draft that Add New creates, with `update` false, and for
		an autosave by the author of an unlocked draft, which updates the
		draft; every other autosave, and every revision, is a post of the type
		`revision`, for which it does not run. A REST save that fails on its
		terms or meta does not run it, and nor does code that calls
		`wp_insert_post` with `$fire_after_hooks` false and does not call
		`wp_after_insert_post` itself.

		The post type is a post type class that `postTypes` of
		`WordPress.plugin` declares, or `Post` or `Page`. WordPress fires the
		action for every post type and passes the post ID, the `WP_Post`,
		whether the save updated an existing post, and the post before the
		save; the generated adapter runs the callback only for a post of this
		type. The callback takes nothing, the post ID, or the post ID and the
		flag: `onSave(postId:Int, update:Bool)`, false when the save created
		the post, as for `saved`; a flag named `creating` is the error
		`WPHX7123`. A method on it cannot also be a lifecycle callback, or be
		registered on another hook or post type (`WPHX7122`).
		It does not take the post before the save, which WordPress passes as
		null for a new post; `CoreHooks.postUpdated` passes both for an update.

		It names a hook only as the hook of `Hook.action`: anywhere else it is
		the error `WPHX7025`.
	**/
	public static macro function afterSave(?postType:Expr):ExprOf<ActionHook<(postId:Int, update:Bool) -> Void>> {
		return WordPress.postTypeAfterSaveHook(postType);
	}

	/**
		The URL of the admin list (`edit.php`), not the public archive, of the
		posts of a post type, for a link in the markup package:

		```haxe
		// markup/TaskLinks.hx
		import wordpresshx.WordPress.PostTypes;

		<a href={PostTypes.listUrl(Task)}>All tasks</a> // admin_url( 'edit.php?post_type=task_board_task' )
		<a href={PostTypes.listUrl(Post)}>All posts</a> // admin_url( 'edit.php' )
		```

		The post type is a post type class that `postTypes` of
		`WordPress.plugin` declares, with the post type name that the
		registration uses, or `Post` or `Page`, as `PostTypes.saved` takes
		it: a class that `postTypes` does not declare is the error
		`WPHX7980`, and a string or a conversion `WPHX7981`. The result is a
		`ValidatedUrl` from WordPress's `admin_url()` with the path
		`edit.php?post_type=<name>` (`edit.php` for `Post`), made and checked
		as `SettingsPage.url` makes it: if an `admin_url` filter returns
		a text that is no safe link, such as `//host`, the link is
		`href=""` and opens the current page.

		The link does not check that the viewer may open the screen (the list
		needs `edit_posts`). Write it where they can, such as in a notice with
		a `capability`. A call outside the markup package is the error
		`WPHX7703`.
	**/
	public static macro function listUrl(?postType:Expr):Expr {
		return wordpresshx._internal.AdminUrlMacros.postList(postType);
	}

	/**
		The URL of the admin screen that adds a post of a post type, for a
		link in the markup package: `admin_url( 'post-new.php?post_type=<name>' )`,
		or `post-new.php` for `Post`, with the post type taken, made and
		checked as `listUrl` takes, makes and checks it.

		```haxe
		<a href={PostTypes.newUrl(Task)}>Add a task</a>
		```

		The link does not check that the viewer may add a post of the type.
		Write it where they can.
	**/
	public static macro function newUrl(?postType:Expr):Expr {
		return wordpresshx._internal.AdminUrlMacros.newPost(postType);
	}
}

/** Compile-time marker for one collected taxonomy. */
final class TaxonomyRegistration {
	/** The value every `Taxonomies.of` call expands to; never emitted. */
	@:noCompletion public static final collected:TaxonomyRegistration = null;

	function new() {}
}

/**
	Custom taxonomies, declared in Haxe. List each in
	`WordPress.plugin({taxonomies: [...]})`.

	The generated plugin registers each taxonomy with `register_taxonomy` on
	`init`, before the post types: public, in the REST API (which the block
	editor uses), with `show_admin_column`, and the capabilities of
	categories: `manage_categories` to manage, edit and delete terms, and
	`edit_posts` to assign them. A taxonomy whose post types all have
	`hiddenFromVisitors` has no pages and is not in the REST API either; one
	that is also on another post type shows the names of all its terms. It flushes the rewrite
	rules when the plugin is activated and deactivated, with its post types.
**/
final class Taxonomies {
	/**
		Declare one taxonomy from a taxonomy class:

		```haxe
		@:structInit final class Topic {}

		Taxonomies.of(Topic, {postTypes: [Task, Post], hierarchical: true})
		```

		A taxonomy class is a `final` `@:structInit` class without fields
		(a field would be term meta, which is not supported yet), with the
		rules of a post type class. Its name gives the taxonomy's name and
		URL slug: the plugin's option prefix and the class name in snake case
		(`task_board_topic`), and the class name in kebab case (`/topic/`),
		which all plugins of a site share; `urlSlug` gives another URL slug.
		WordPress allows 32 characters; `name` names another one. WordPress
		stores the name with every term, so renaming the class, or the plugin
		slug, hides the existing terms; set `name` to keep the old one.

		The options:

		- `postTypes` (required): the post types to attach to, each a post
		  type class that `postTypes` of `WordPress.plugin` declares, or
		  `Post` or `Page`.
		- `name`: the taxonomy name, such as `"rcp_cuisine"`.
		- `urlSlug`: the start of the URLs of its terms, in place of the class
		  name, such as `"recipe-topics"`, as for `PostTypes.of`.
		- `singular` and `plural`: the names of one term and of several, from
		  which every label is made; the class name in words, and that with
		  `s`, by default.
		- `hierarchical`: whether a term may have a parent, as categories
		  do; `false` by default, for flat terms as tags are. A user who may
		  edit posts may create flat terms, and only one with
		  `manage_categories` hierarchical ones, as for core's own.

		The taxonomy class is required: a call without it is the error
		`WPHX7062`. It is optional in the signature only, so that an editor
		can complete an entry that is still being typed.
	**/
	public static macro function of(?taxonomy:Expr, ?options:Expr):ExprOf<TaxonomyRegistration> {
		return WordPress.collectTaxonomy(taxonomy, options);
	}
}

#if macro
/** A plan value and where the declaration that made it is written; the position is for diagnostics and is not part of the plan. */
private typedef Collected<T> = {
	final value:T;
	final position:Position;
}

/** What calls a markup-package function through generated PHP. */
private enum MarkupCaller {
	/** The adapter of a hook callback. */
	HookCaller;

	/** The render adapter of this dynamic block. */
	BlockCaller(block:String);

	/** The page method of the settings page with this slug, which prints the function's result as its intro. */
	SettingsPageCaller(slug:String);

	/** The notice method of an admin notice, which shows the function's result as the notice's message. */
	NoticeCaller;

	/** The page method of the admin page with this slug, which prints the function's result as its body. */
	AdminPageCaller(slug:String);
}

/** A markup-package function that generated PHP calls. */
private typedef PlannedMarkupFunction = {
	final caller:MarkupCaller;
	final className:String;
	final methodName:String;
	final parameters:Array<PluginHookParameter>;

	/** The settings objects the function takes after `parameters`, each named by its settings class. */
	final settings:Array<PluginSettingsParameter>;

	/** The planned result of a hook or sanitize callback in `wordpress-hx-private-callbacks`; null elsewhere. */
	final result:Null<PluginHookValue>;

	/**
		The parameter that takes a loader's result, at `index`: second, after
		the attributes record or the settings object, or later, after a
		block's context record and inner content; with the result's
		`RestRules.responseSignature`; null when the function has no loader.
	**/
	final loaded:Null<LoadedParameter>;

	/**
		The `RestRules.querySignature` of the query values that a route
		handler takes in its parameter `query`, right after `parameters`;
		null when it takes none, and for every other function.
	**/
	final query:Null<String>;

	/**
		The `RestRules.bodySignature` of the JSON body that a route handler
		takes in its parameter `body`, right after `parameters` and `query`;
		null when it takes none, and for every other function.
	**/
	final body:Null<String>;

	/**
		The `RestRules.responseSignature` of the closed set that the
		sanitize callback of a post meta field takes and returns, whose words
		the plan passes and expects as `HookString`; null for every other
		function.
	**/
	final choice:Null<String>;
}

private typedef LoadedParameter = {
	final name:String;
	final index:Int;
	final signature:String;
}

private typedef HookContract = {
	final name:String;
	final isFilter:Bool;
	final arguments:Array<{name:String, t:Type}>;
	final result:Type;

	/** `<class>.<field>` of a contract the project declared; null for a reviewed contract of `Hooks`. */
	final declaration:Null<String>;

	/**
		Every argument WordPress passes, as the plan records it, when not all
		of them are `arguments`: `PostTypes.saved`, `PostTypes.restSaved` and
		`PostTypes.afterSave`, whose hooks pass a `WP_Post`, a
		`WP_REST_Request` and the post before the save among the values a
		callback takes (`ContractSkipped`, `ContractPostId`,
		`ContractPostOfType`). Null when `arguments` are all the arguments.
	**/
	final ?layout:Array<PluginContractParameter>;

	/**
		The post type of `PostTypes.afterSave(postType)`, whose hook,
		`wp_after_insert_post`, runs for every post type: the registration
		records it (`PluginHook.postType`), and the plan holds no contract for
		it. Null for every other hook.
	**/
	final ?postType:String;
}

/** A hook reference: a static field of type `ActionHook` or `FilterHook`, initialized with a literal hook name. */
private typedef HookReference = {
	final name:String;
	final isFilter:Bool;
	final callbackType:Type;
}

/** A declared contract in the plan, and the `<class>.<field>` that declares it. */
/** What `WordPress.coreHookIndex` reads from `CoreHooks`; `source` is the file it read. */
private typedef CoreHookIndex = {
	final source:String;
	final fields:Map<String, ClassField>;
	final withoutContract:Map<String, Bool>;
	final refused:Map<String, String>;
	final overridden:Map<String, String>;
	final dynamicHooks:Array<String>;

	/** The names with a `/`, `-` or `.` that WordPress 7.0 fires as they are, without a contract. */
	final separated:Map<String, Bool>;
}

private typedef DeclaredContract = {
	final contract:PluginHookContract;
	final declaration:String;
}

/** A loader as `WordPress.loaderCall` read it, before the markup function names the parameter that takes its result. */
typedef LoadedCall = {
	final display:String;

	/** Its return type as written. */
	final shown:String;

	final type:Type;
	final result:PluginResponse;
	final loader:String->PluginLoader;
}

/** A resolved public static project method, before hook- or route-specific checks. */
typedef StaticMethod = {
	final className:String;
	final methodName:String;
	final display:String;
	final arguments:Array<{name:String, opt:Bool, t:Type}>;
	final result:Type;
	final location:PluginSourceRange;
}

/** The first `wordpresshx.api` class that a project class names, directly or through other project classes. */
private typedef ApiUse = {
	final api:String;
	final owner:String;
	final position:Position;
}

/** Hooks with the position of their callback reference, routes with the position of their handler. */
private typedef CollectedOptions = {
	final hooks:Array<Collected<PluginHook>>;
	final routes:Array<Collected<PluginRoute>>;
	final settingsPages:Array<PluginSettingsPage>;
	final postTypes:Array<Collected<PluginPostType>>;
	final taxonomies:Array<Collected<PluginTaxonomy>>;
	final blocks:Array<Collected<PluginBlock>>;
	final editor:Array<Collected<PluginEditorExtension>>;
	final lifecycle:PluginLifecycle;

	/** The admin notices with the position of their message function reference. */
	final notices:Array<Collected<PluginAdminNotice>>;

	/** The admin pages with the position of their body reference. */
	final adminPages:Array<Collected<PluginAdminPage>>;

	/** The lifecycle callbacks with the position of their method reference, for the adapter name checks. */
	final lifecycleCallbacks:Array<Collected<PluginHookCallback>>;

	final externPhp:Array<String>;
}

/** A collected route as its template shows it, for the duplicate and unreachable-route checks. */
private typedef RouteShape = {
	/** The method, namespace, and template, such as `GET recipe-cards/v1/posts/{id}`. */
	final display:String;

	final method:PluginRouteMethod;

	/** The method and the path with only the names of its values, such as `GET /posts/{id}`: the route's name in the REST client. */
	final clientName:String;

	/** `RestRules.routeKey`: the same for two routes that match the same requests. */
	final key:String;

	/**
		The route pattern under which WordPress stores the route,
		`/<namespace><path>`. WordPress keeps the routes of one pattern
		together, in the place of the first of them (`WP_REST_Server::register_route`).
	**/
	final pattern:String;

	/** The path's segments between slashes, or null when a value has a pattern of its own, which the macro does not compare. */
	final segments:Null<Array<RouteSegment>>;
}

/** How the class checks of `WordPress.recordClass` name the class that a declaration takes. */
typedef RecordClassRole = {
	/** The declaration, such as `SettingsPage.of`. */
	final call:String;

	/** A class name to show in a fix. */
	final example:String;

	/** What the class is, such as `Settings class`. */
	final noun:String;

	/** What its `@:structInit` constructor builds. */
	final builds:String;

	/** Why it may hold no other members. */
	final holds:String;

	/** Whether it must be the only type of its module. */
	final ownModule:Bool;

	/** A field to show in a fix when it must have one, else null. */
	final exampleField:Null<String>;
}

/** One segment of a route path made only of literal text and values with the pattern of their type. */
private enum RouteSegment {
	/** Literal text, lowercased: WordPress matches routes without regard to case. */
	SegmentText(lower:String);

	/** One `Int` value: digits. */
	SegmentDigits;

	/** One `String` value: any characters except `/`. */
	SegmentAny;

	/** Literal text and values together, written canonically; it matches only what an identical segment matches, as far as this check knows. */
	SegmentMixed(canonical:String);
}

/** The editor translates this literal at its declaration, whether it came from the panel or its post type. */
private typedef PanelTitle = {
	final text:String;
	final position:Position;
}

/** What `Editor.metaPanel`'s `controls` gives one field instead of the panel's own control. */
private enum MetaPanelChoice {
	/** `Hidden`: no control. */
	HiddenField;

	/** A component of the editor package, `member` as `editorMember` reads it. */
	OwnControl(target:Expr, member:{className:String, path:String});
}
#end

/** Haxe-first WordPress declarations collected at compile time. */
@:allow(wordpresshx._internal.ThemeDeclaration)
@:allow(wordpresshx._internal.AdminPageMacros)
final class WordPress {
	#if macro
	/*
		Every static variable that holds one compile's state has an
		initializer. A compile server (`haxe --wait`) keeps the macro
		interpreter between requests and resets only the statics that have
		one, so a static without one would keep the last request's value:
		`collected` would make the next request fail with "A project may
		declare exactly one WordPress plugin". `coreIndex` is the one static
		kept across requests on purpose.
	 */
	static var collected:Null<PluginPlan> = null;

	/** The class that declared `collected`, for the report of a second declaration. */
	static var collectedIn = "";

	static var writerRegistered = false;

	/** Non-null only while `WordPress.plugin` types its `hooks` entries; each position is the callback reference. */
	static var hookCollection:Null<Array<Collected<PluginHook>>> = null;

	/** The declared contracts of the registered hooks, one per hook name, in first-registration order. */
	static var declaredContracts:Array<DeclaredContract> = [];

	/** The field that declares each hook that the compile has registered or fired so far, by hook name. */
	static var usedDeclarations:Map<String, String> = [];

	/**
		For each hook callback, by `<class>.<method>`, where its first
		registration's hook passes its parameters (`adapterArguments`) and
		that hook: one adapter serves every registration of a callback.
	**/
	static var adapterArgumentsSeen:Map<String, {key:String, contract:HookContract}> = [];

	/** Non-null only while `WordPress.plugin` types its `routes` entries; each position is the handler reference. */
	static var routeCollection:Null<Array<Collected<PluginRoute>>> = null;

	/** The REST namespace of every route of the plugin, read before its routes. */
	static var restNamespace = "";

	/** The shapes of the routes collected so far, in registration order. */
	static var routeShapes:Array<RouteShape> = [];

	/** The route of each ability name, as messages show it. */
	static var abilityRoutes:Map<String, String> = [];

	/** Non-null only while `WordPress.plugin` types its `settings` entries; each position is the settings class reference. */
	static var settingsPageCollection:Null<Array<Collected<PluginSettingsPage>>> = null;

	/**
		Every settings page of the plugin, collected before its hooks and
		routes so that their callbacks can take settings classes as
		parameters.
	**/
	static var declaredPages:Array<PluginSettingsPage> = [];

	/** The plugin's name, the default title of a settings page; known before the settings are collected. */
	static var pluginName = "";

	/** Non-null only while `WordPress.plugin` types its `notices` entries; each position is the message function reference. */
	static var noticeCollection:Null<Array<Collected<PluginAdminNotice>>> = null;

	/** Non-null only while `WordPress.plugin` types its `postTypes` entries; each position is the post type class reference. */
	static var postTypeCollection:Null<Array<Collected<PluginPostType>>> = null;

	/**
		Every post type of the plugin, collected before its taxonomies, hooks
		and editor entries so that they can name post types by class.
	**/
	static var declaredPostTypes:Array<PluginPostType> = [];

	/** Non-null only while `WordPress.plugin` types its `taxonomies` entries; each position is the taxonomy class reference. */
	static var taxonomyCollection:Null<Array<Collected<PluginTaxonomy>>> = null;

	/**
		In the editor compile, the post type name of each post type class that
		`postTypes` declares, by the class's simple name, read from the
		declaration as written: the editor compile collects no post type.
	**/
	static var editorPostTypeNames:Map<String, String> = [];

	/** Explicit singular labels retain their class expressions because two imports can share a written name. */
	static var editorPostTypeLabels:Array<{reference:Expr, title:PanelTitle}> = [];

	/** Non-null only while `WordPress.plugin` types its `blocks` entries; each position is the attributes class reference. */
	static var blockCollection:Null<Array<Collected<PluginBlock>>> = null;

	/**
		In the editor compile, each block's browser registration, typed where
		`WordPress.plugin` is written and stored for `editorRegistrations`.
	**/
	static var editorBlocks:Array<Expr> = [];

	/** Non-null only while `WordPress.plugin` types its `editor` entries; each position is the entry's name or member reference. */
	static var editorCollection:Null<Array<Collected<PluginEditorExtension>>> = null;

	/** In the editor compile, each `editor` entry's registration, typed where `WordPress.plugin` is written. */
	static var editorEntries:Array<Expr> = [];

	/** The editor plugin name of each `Editor.metaPanel` collected so far, which a sidebar may not take. */
	static var metaPanelPluginNames:Map<String, String> = new Map();

	/** In the editor compile, each `editor` entry as `<kind> <name>`, for the plan's cross-check. */
	static var editorPlan:Array<String> = [];

	/** In the view script's compile, each block's view script function as `<block name> <function>`, for the plan's cross-check. */
	static var viewPlan:Array<String> = [];
	#end

	/**
		Declare the project as an ordinary classic WordPress theme: its
		header, a document shell, and templates that WordPress's template
		hierarchy picks. Every template prints the markup of a server HXX
		function; wphx generates the native `style.css`, `functions.php`,
		`header.php`, `footer.php` and one PHP file for each template.
	**/
	public static macro function theme(?options:ExprOf<ThemeOptions>):ExprOf<ThemeDefinition> {
		if (!Context.defined(IDE_DEFINE)) {
			return wordpresshx._internal.ThemeDeclaration.declare(options);
		}
		return try {
			wordpresshx._internal.ThemeDeclaration.declare(options);
		} catch (error:haxe.macro.Expr.Error) {
			PluginError.reportAgain(error);
		}
	}

	/**
		Declare the project as an ordinary WordPress plugin. The zero-argument
		form derives every conventional value from the scaffold identity.
	**/
	public static macro function plugin(?options:ExprOf<PluginOptions>):ExprOf<PluginDefinition> {
		if (!Context.defined(IDE_DEFINE)) {
			return declarePlugin(options);
		}
		return try {
			declarePlugin(options);
		} catch (error:haxe.macro.Expr.Error) {
			PluginError.reportAgain(error);
		}
	}

	#if macro
	/**
		`-D wordpress-hx-ide`: the compile is one that the editor configuration
		of wphx (IdeConfiguration in the CLI) gives a Haxe language server.
		When an error leaves a macro's `Context.typeExpr`, Haxe 4.3.7 answers
		an editor's diagnostics request without any diagnostic on a compile
		server, which the VS Code Haxe extension uses, and with only the error
		text without one. An error in a declaration of `WordPress.plugin`,
		such as a hook callback that does not fit its hook, is one: the macro
		of the declaration reports it while `WordPress.plugin` types it. Haxe
		lists an error that the outermost macro reports, so in this compile
		`WordPress.plugin` reports such an error again (`PluginError.reportAgain`), and
		the compile goes on to the next one. wphx's own compiles do not define
		it and stop at the first error. An error that `Context.fatalError`
		raises cannot be caught, and stays unlisted. The editor compile's
		`editorRegistrations` also checks no plan in this compile.
	**/
	static inline final IDE_DEFINE = "wordpress-hx-ide";

	static function declarePlugin(options:Null<ExprOf<PluginOptions>>):ExprOf<PluginDefinition> {
		final position = Context.currentPos();
		// The editor compile reads only `blocks` and `editor`, also in a display request: it types their options
		// through the Gutenberg builder, which gives them their types.
		if (isEditorCompile()) {
			return editorPlugin(options, position);
		}
		if (isDisplayRequest()) {
			return displayedPlugin(options);
		}
		final local = Context.getLocalClass();
		final declaredIn = local == null ? "" : local.get().pack.concat([local.get().name]).join(".");
		final first = collected;
		if (first != null) {
			PluginErrors.SecondPlugin.fail("`WordPress.plugin` is declared a second time here; the first declaration is in `"
				+ collectedIn
				+ "`, line "
				+ first.location.startLine,
				position);
		}
		if (wordpresshx._internal.ThemeDeclaration.collected != null) {
			PluginErrors.PluginAndTheme.fail("`WordPress.plugin` is declared here, but `" + wordpresshx._internal.ThemeDeclaration.collectedIn
				+ "` declares `WordPress.theme`", position);
		}
		final slug = requiredDefine("wordpress-hx-project-id", position);
		final profile = requiredDefine("wordpress-hx-profile", position);
		if (profile != "wp70-release") {
			PluginErrors.WrongProfile.fail("The project's `profile.id` is `"
				+ PluginError.quote(profile)
				+ "`, but `WordPress.plugin` builds plugins for WordPress 7.0 only", position);
		}
		if (!PluginPlanRules.validSlug(slug)) {
			PluginErrors.InvalidProjectId.fail("`projectId` `" + PluginError.quote(slug) + "` " + slugRule(slug), suggestedSlug(slug), position);
		}
		// wphx compiles the entry point again to check the plan against this declaration (checkPlannedPlugin).
		final entryPoint = Context.definedValue("wordpress-hx-entry-point");
		if (entryPoint != null && declaredIn != entryPoint) {
			PluginErrors.PluginOutsideEntryPoint.fail("`WordPress.plugin` is in `" + declaredIn + "`, but `entryPoint` in `wordpress-hx.json` is `"
				+ entryPoint + "`", entryPoint, position);
		}

		final displayName = PluginPlanRules.defaultDisplayName(slug);
		final values = [
			"name" => displayName,
			"description" => displayName + " generated by WordPressHx.",
			"version" => "0.0.0",
			"author" => "WordPressHx project",
			"license" => "GPL-2.0-or-later",
			"updateUri" => PluginPlanRules.NO_UPDATE_URI,
			"namespace" => PhpTargetRules.defaultNamespace(slug)
		];
		declaredPages = [];
		declaredPostTypes = [];
		metaPanelPluginNames = new Map();
		declaredContracts = [];
		adapterArgumentsSeen = [];
		restNamespace = RestRules.defaultNamespace(slug);
		routeShapes = [];
		abilityRoutes = [];
		final declared:CollectedOptions = options == null ? noOptions() : readOptions(options, values);
		final planned = plannedSettings(position);
		if (planned != null && planned.length > declared.settingsPages.length) {
			PluginErrors.PlanDiffers.fail("The plugin plan lists " + count(planned.length, "settings page") + ", but `WordPress.plugin` declares "
				+ declared.settingsPages.length,
				position);
		}
		AdminPageMacros.checkPlan([for (page in declared.adminPages) page.value], [for (postType in declared.postTypes) postType.value], position);
		validate(values, PhpTargetRules.defaultNamespace(slug), position);
		checkAdapterNames(declared);
		collected = {
			slug: slug,
			profile: profile,
			name: required(values, "name", position),
			description: required(values, "description", position),
			version: required(values, "version", position),
			author: required(values, "author", position),
			license: required(values, "license", position),
			updateUri: required(values, "updateUri", position),
			php: {
				namespace: required(values, "namespace", position)
			},
			location: sourceLocation(position),
			hookContracts: [for (declaredContract in declaredContracts) declaredContract.contract],
			hooks: [for (hook in declared.hooks) hook.value],
			routes: [for (route in declared.routes) route.value],
			settingsPages: declared.settingsPages,
			postTypes: [for (postType in declared.postTypes) postType.value],
			taxonomies: [for (taxonomy in declared.taxonomies) taxonomy.value],
			blocks: [for (block in declared.blocks) block.value],
			editor: [for (entry in declared.editor) entry.value],
			lifecycle: declared.lifecycle,
			notices: [for (notice in declared.notices) notice.value],
			adminPages: [for (page in declared.adminPages) page.value],
			externPhp: declared.externPhp
		};
		collectedIn = declaredIn;
		registerWriter(position);
		return macro({target: wordpresshx.WordPress.WordPressTarget.Plugin} : wordpresshx.WordPress.PluginDefinition);
	}
	#end

	/**
		The body of the editor compile's `main` (`wordpresshx.EditorEntry`).
		The block script's compile registers every block that
		`WordPress.plugin` declares in the entry point class; the editor
		extensions script's compile (`-D wordpress-hx-editor-extensions`) runs
		its `editor` entries. Both keep declaration order. Each registration
		was typed where it is written, so names resolve through that module's
		imports and errors point at it. The entry point class itself is not
		part of either script.
	**/
	public static macro function editorRegistrations():Expr {
		final position = Context.currentPos();
		final entryPoint = requiredDefine("wordpress-hx-entry-point", position);
		switch Context.getType(entryPoint) {
			case TInst(reference, _):
				// Typing each static initializer runs WordPress.plugin in editor mode.
				for (field in reference.get().statics.get()) {
					field.expr();
				}
			case _:
				PluginErrors.EntryPointWithoutPlugin.fail("The entry point `" + entryPoint + "` is not a class, so it declares no `WordPress.plugin`",
					entryPoint, position);
		}
		final registrations = isExtensionsCompile() ? editorEntries : editorBlocks;
		// The editor configuration has no plan, and gives the block script's compile also to a plugin without blocks.
		if ((isViewCompile() ? viewPlan.length : registrations.length) == 0 && !Context.defined(IDE_DEFINE)) {
			PluginErrors.PlanDiffers.fail("The plugin plan lists "
				+ (isExtensionsCompile() ? "editor entries" : isViewCompile() ? "view scripts" : "blocks")
				+ ", but `WordPress.plugin` in `"
				+ entryPoint
				+ "` declares none",
				position);
		}
		if (isExtensionsCompile()) {
			writeEditorPlan(position, editorPlan);
		} else if (isViewCompile()) {
			writeEditorPlan(position, viewPlan);
		}
		return macro $b{registrations};
	}

	#if macro
	/**
		Define each module of `pack` below the project's source roots as
		stand-in classes before anything loads it, and refuse every use of
		them after typing. wphx stubs the editor package in the server
		compiles and the markup package in the editor compile: each package is
		code that only the other side can type, and the entry point imports it
		to name a view or a render function, which this compile never types.

		Haxe resolves a module from the class path in its search order, where a
		later `-cp` comes first, and a
		file `<Module>.<platform>.hx` beside `<Module>.hx` is the same module,
		so a module is stubbed once, from the file Haxe would read:
		`<Module>.js.hx` in the editor compile, `<Module>.hx` in the server
		compiles, and otherwise the first platform file by name.
		`import.hx` is not a module. Each module-level type of the file becomes
		an extern class, positioned at the real file, that has every static
		member name the file declares as a function that accepts and returns
		anything; a use therefore types, and the check after typing reports it.
		The names come from reading the file's text, not from Haxe, so a
		member the scan misses gets Haxe's own "has no field" error instead.
		The text of each line from its first `//` is left out
		(withoutLineCommentText).
	**/
	public static function stubPackage(pack:String):Void {
		final roots = Context.definedValue("wordpress-hx-source-roots");
		if (roots == null || roots.length == 0) {
			return;
		}
		final modules = new Map<String, String>();
		final order:Array<String> = [];
		final relative = pack.split(".").join("/");
		for (root in searchOrder(roots.split(","))) {
			scanStubDirectory(pack, haxe.io.Path.join([root, relative]), modules, order);
		}
		for (module in order) {
			defineStub(module, modules.get(module));
		}
		stubbedPackages.push(pack);
		if (!stubCheckRegistered) {
			stubCheckRegistered = true;
			Context.onAfterTyping(checkStubUse);
		}
	}

	/**
		The source roots in the order Haxe searches them: the compile's class
		path order, in which the last `-cp` comes first. A root that is not on
		the class path comes last.
	**/
	static function searchOrder(roots:Array<String>):Array<String> {
		final classPath = [
			for (entry in Context.getClassPath())
				if (entry.length > 0) absoluteDirectory(entry)
		];
		final rank = (root:String) -> {
			final index = classPath.indexOf(absoluteDirectory(root));
			return index < 0 ? classPath.length : index;
		};
		final ordered = roots.copy();
		haxe.ds.ArraySort.sort(ordered, (left, right) -> rank(left) - rank(right));
		return ordered;
	}

	static function absoluteDirectory(path:String):String {
		return haxe.io.Path.removeTrailingSlashes(haxe.io.Path.normalize(FileSystem.absolutePath(path)));
	}

	/** The packages this compile stubs, for the check after typing. */
	static var stubbedPackages:Array<String> = [];

	static var stubCheckRegistered = false;

	/** Marks a class that `stubPackage` defined in place of a module of the other side. */
	static inline final STUB_META = ":wordpressHxStub";

	static final STUB_MODULE_FILE = ~/^([A-Z][A-Za-z0-9_]*)(?:\.[a-z0-9]+)?\.hx$/;
	static final STUB_PACKAGE_DIRECTORY = ~/^[a-z_][A-Za-z0-9_]*$/;
	static final STUB_TYPE = ~/^[ \t]*(?:@[^\n]*?[ \t]+)*(?:(?:extern|final|abstract|enum)[ \t]+)*(?:class|interface|enum|abstract|typedef)[ \t]+([A-Z][A-Za-z0-9_]*)/m;
	static final STUB_STATIC = ~/\bstatic[ \t]+(?:(?:public|private|inline|final|dynamic|override|extern|macro)[ \t]+)*(?:function|var|final)[ \t]+([A-Za-z_][A-Za-z0-9_]*)/;

	/** Record each module below `directory` that no source root Haxe searches first has, with the file Haxe reads for it. */
	static function scanStubDirectory(pack:String, directory:String, modules:Map<String, String>, order:Array<String>):Void {
		if (!FileSystem.exists(directory) || !FileSystem.isDirectory(directory)) {
			return;
		}
		final names = FileSystem.readDirectory(directory);
		names.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		for (name in names) {
			final path = haxe.io.Path.join([directory, name]);
			if (FileSystem.isDirectory(path)) {
				if (STUB_PACKAGE_DIRECTORY.match(name)) {
					scanStubDirectory(pack + "." + name, path, modules, order);
				}
				continue;
			}
			if (!STUB_MODULE_FILE.match(name)) {
				continue;
			}
			final typeName = STUB_MODULE_FILE.matched(1);
			final module = pack + "." + typeName;
			if (!modules.exists(module)) {
				// The file Haxe reads: `<Module>.js.hx` in the editor compile, which targets JavaScript, else `<Module>.hx`.
				final platform = haxe.io.Path.join([directory, typeName + ".js.hx"]);
				final plain = haxe.io.Path.join([directory, typeName + ".hx"]);
				order.push(module);
				modules.set(module, Context.defined("js")
					&& FileSystem.exists(platform) ? platform : FileSystem.exists(plain) ? plain : path);
			}
		}
	}

	/**
		`source` without the text of each line from its first `//`, so that a
		line comment never names a stand-in type or member (`// class Foo`).
		A save that changes only the text of line comments, and no line
		break, therefore leaves the names as they were, as wphx dev's
		comment-only saves require (CommentBlindInputs): before a line's
		first comment, its text is the same. A declaration that follows a
		`//` inside a string on its line is missed, and Haxe reports its use
		as a missing field.
	**/
	static function withoutLineCommentText(source:String):String {
		return [
			for (line in source.split("\n")) {
				final comment = line.indexOf("//");
				comment < 0 ? line : line.substr(0, comment);
			}
		].join("\n");
	}

	static function defineStub(module:String, file:String):Void {
		final source = withoutLineCommentText(File.getContent(file));
		final parts = module.split(".");
		final mainType = parts.pop();
		final typeNames = [mainType];
		var rest = source;
		while (STUB_TYPE.match(rest)) {
			final name = STUB_TYPE.matched(1);
			final declaration = STUB_TYPE.matched(0);
			if (typeNames.indexOf(name) < 0 && declaration.indexOf("private ") < 0) {
				typeNames.push(name);
			}
			rest = STUB_TYPE.matchedRight();
		}
		final members:Array<String> = [];
		rest = source;
		while (STUB_STATIC.match(rest)) {
			final name = STUB_STATIC.matched(1);
			if (members.indexOf(name) < 0) {
				members.push(name);
			}
			rest = STUB_STATIC.matchedRight();
		}
		final position = Context.makePosition({file: absolutePath(file), min: 0, max: 0});
		final types:Array<TypeDefinition> = [
			for (name in typeNames)
				{
					pack: parts,
					name: name,
					pos: position,
					kind: TDClass(null, [], false, true, false),
					fields: [
						for (member in members)
							{
								name: member,
								access: [APublic, AStatic],
								// A function of any arguments and result: the use types, and checkStubUse refuses it.
								kind: FFun({
									params: [{name: "A"}, {name: "R"}],
									args: [{name: "rest", type: macro :haxe.Rest<A>}],
									ret: macro :R,
									expr: null
								}),
								pos: position
							}
					],
					isExtern: true,
					meta: [{name: STUB_META, params: [macro $v{module}], pos: position}]
				}
		];
		Context.defineModule(module, types);
	}

	/** The module a stub class stands in for, or null for a real class. */
	static function stubModule(owner:ClassType):Null<String> {
		final entry = owner.meta.extract(STUB_META)[0];
		return entry == null ? null : switch entry.params[0].expr {
			case EConst(CString(module, _)): module;
			case _: null;
		};
	}

	/**
		After typing, refuse every expression of the project's own code that
		names a stub: that code would run on the side that cannot compile the
		stubbed module.
	**/
	static function checkStubUse(types:Array<ModuleType>):Void {
		// A display request that finds nothing at the cursor, and every usages request, reach this with code typed as written.
		if (isDisplayRequest()) {
			return;
		}
		final roots = Context.definedValue("wordpress-hx-source-roots");
		final sourceRoots = roots == null ? [] : roots.split(",");
		for (type in types) {
			switch type {
				case TClassDecl(reference):
					final owner = reference.get();
					if (stubModule(owner) != null || !inSourceRoot(Context.getPosInfos(owner.pos).file, sourceRoots)) {
						continue;
					}
					final ownerPath = owner.pack.concat([owner.name]).join(".");
					if (owner.superClass != null) {
						rejectStubType(ownerPath, TInst(owner.superClass.t, owner.superClass.params), owner.pos);
					}
					for (parent in owner.interfaces) {
						rejectStubType(ownerPath, TInst(parent.t, parent.params), owner.pos);
					}
					final fields = owner.fields.get().concat(owner.statics.get());
					if (owner.constructor != null) {
						fields.push(owner.constructor.get());
					}
					for (field in fields) {
						// A field's type is its signature too: parameter, result, and variable types.
						rejectStubType(ownerPath, field.type, field.pos);
						final body = field.expr();
						if (body != null) {
							rejectStubUse(ownerPath, body);
						}
					}
					if (owner.init != null) {
						rejectStubUse(ownerPath, owner.init);
					}
				case TEnumDecl(reference):
					final owner = reference.get();
					if (inSourceRoot(Context.getPosInfos(owner.pos).file, sourceRoots)) {
						for (constructor in owner.constructs) {
							rejectStubType(owner.pack.concat([owner.name]).join("."), constructor.type, constructor.pos);
						}
					}
				case TTypeDecl(reference):
					final owner = reference.get();
					if (inSourceRoot(Context.getPosInfos(owner.pos).file, sourceRoots)) {
						rejectStubType(owner.pack.concat([owner.name]).join("."), owner.type, owner.pos);
					}
				case TAbstract(reference):
					final owner = reference.get();
					if (inSourceRoot(Context.getPosInfos(owner.pos).file, sourceRoots)) {
						rejectStubType(owner.pack.concat([owner.name]).join("."), owner.type, owner.pos);
					}
			}
		}
	}

	static function rejectStubUse(ownerPath:String, expression:TypedExpr):Void {
		final stub = switch expression.expr {
			case TField(_, FStatic(reference, _)) | TNew(reference, _, _) | TTypeExpr(TClassDecl(reference)): stubModule(reference.get());
			case _: null;
		};
		if (stub != null) {
			refuseStub(ownerPath, stub, expression.pos);
		}
		// Types that an expression names without calling anything: locals, function signatures, and catches.
		switch expression.expr {
			case TVar(variable, _):
				rejectStubType(ownerPath, variable.t, expression.pos);
			case TFunction(method):
				for (argument in method.args) {
					rejectStubType(ownerPath, argument.v.t, expression.pos);
				}
				rejectStubType(ownerPath, method.t, expression.pos);
			case TTry(_, catches):
				for (handler in catches) {
					rejectStubType(ownerPath, handler.v.t, handler.expr.pos);
				}
			case TCast(_, TClassDecl(reference)):
				final module = stubModule(reference.get());
				if (module != null) {
					refuseStub(ownerPath, module, expression.pos);
				}
			case _:
		}
		TypedExprTools.iter(expression, inner -> rejectStubUse(ownerPath, inner));
	}

	/** Refuse a type that names a stub anywhere: itself, a type parameter, a function or structure type, or through a project typedef. */
	static function rejectStubType(ownerPath:String, type:Type, position:Position):Void {
		final module = stubInType(type, []);
		if (module != null) {
			refuseStub(ownerPath, module, position);
		}
	}

	static function stubInType(type:Type, visiting:Array<String>):Null<String> {
		final inParameters = (parameters:Array<Type>) -> {
			var found:Null<String> = null;
			for (parameter in parameters) {
				if (found == null) {
					found = stubInType(parameter, visiting);
				}
			}
			return found;
		};
		return switch type {
			case TInst(reference, parameters):
				final module = stubModule(reference.get());
				module != null ? module : inParameters(parameters);
			case TEnum(_, parameters) | TAbstract(_, parameters):
				inParameters(parameters);
			case TType(reference, parameters):
				final key = reference.toString();
				final found = inParameters(parameters);
				if (found != null || visiting.indexOf(key) >= 0) {
					found;
				} else {
					stubInType(reference.get().type, visiting.concat([key]));
				}
			case TFun(arguments, result):
				final found = inParameters([for (argument in arguments) argument.t]);
				found != null ? found : stubInType(result, visiting);
			case TAnonymous(anonymous):
				inParameters([for (field in anonymous.get().fields) field.type]);
			case TMono(reference):
				final resolved = reference.get();
				resolved == null ? null : stubInType(resolved, visiting);
			case TLazy(lazy):
				stubInType(lazy(), visiting);
			case TDynamic(inner):
				inner == null ? null : stubInType(inner, visiting);
		};
	}

	static function refuseStub(ownerPath:String, module:String, position:Position):Void {
		final pack = Lambda.find(stubbedPackages, candidate -> StringTools.startsWith(module, candidate + ".")) ?? module.substr(0, module.lastIndexOf("."));
		final side = isEditorCompile() ? "of the markup package `" + pack + "`, whose code runs only on the server" : "of the editor package `"
			+ pack
			+ "`, whose code runs in the browser";
		PluginErrors.OtherSideCode.fail("`" + ownerPath + "` uses `" + module + "` " + side, module, pack, position);
	}

	static function isEditorCompile():Bool {
		return Context.defined("wordpress-hx-editor");
	}

	/**
		Whether this compile answers an editor's display request (`haxe
		--display`): hover, completion, signature help, a definition, or the
		usages of a name. Such a compile does not inline (so `Priority.Late`
		is a field access, not a constant), and except for usages and
		implementations it stops once it has typed the expression at the
		cursor and skips the bodies and field initializers of the other
		modules (so `ClassField.expr()` is null there, as for every `Hooks`
		field). The declarations of
		`WordPress.plugin` therefore neither check nor collect in one
		(`displayedPlugin`, `displayed`). A usages request defines no
		`display` when it is written as `file@offset@usage`, so the request's
		kind decides. The editor's diagnostics request has no kind: it is a
		full compile, and runs every check, as `wphx check` does.
	**/
	static function isDisplayRequest():Bool {
		return switch Context.getDisplayMode() {
			case None: false;
			case _: true;
		};
	}

	/**
		`WordPress.plugin` in a display request of a server compile: the
		options typed as `PluginOptions`, so that the editor completes option
		names, and each declaration in a list types the arguments that the
		server compile owns (`displayed`): all of a hook, route or settings
		page, a block's attributes class and its `render` and `load`, and
		nothing of an editor entry. Nothing is collected, checked or
		written. The editor compile keeps `editorPlugin`, which types the
		`blocks` and `editor` entries through the Gutenberg builder, so that
		their options have their types there.
	**/
	static function displayedPlugin(options:Null<Expr>):Expr {
		final definition = macro({target: wordpresshx.WordPress.WordPressTarget.Plugin} : wordpresshx.WordPress.PluginDefinition);
		if (options == null || isNullLiteral(options)) {
			return definition;
		}
		return macro {
			final options:wordpresshx.WordPress.PluginOptions = $options;
			$definition;
		};
	}

	/**
		A declaration in a display request: each written argument typed as a
		statement, then `marker`, the value the declaration has in a build.
		The arguments keep the editor's cursor, so the request finds it in
		any of them; an absent optional argument is left out.
	**/
	static function displayed(arguments:Array<Null<Expr>>, marker:Expr):Expr {
		final statements = [
			for (argument in arguments)
				if (argument != null && !isNullLiteral(argument)) argument
		];
		statements.push(marker);
		return macro $b{statements};
	}

	/** The values of the fields `names` of `options`, an object literal; none for options of another shape. */
	static function optionValues(options:Null<Expr>, names:Array<String>):Array<Null<Expr>> {
		return switch options == null ? null : options.expr {
			case EObjectDecl(fields): [for (field in fields) if (names.indexOf(field.field) >= 0) field.expr];
			case EDisplay(inner, _) | EParenthesis(inner): optionValues(inner, names);
			case _: [];
		};
	}

	/** `<entry package>.editor`, the browser package of the views. */
	static function editorPackage(position:Position):String {
		final parts = requiredDefine("wordpress-hx-entry-point", position).split(".");
		parts.pop();
		return parts.concat(["editor"]).join(".");
	}

	/**
		`WordPress.plugin` in the editor compile: only `blocks` is read. Hooks,
		routes, settings, render functions and the header are server code or
		server metadata that the server compile checks; they are never typed
		here. A server module that the entry point imports by name is still
		loaded and typed for JavaScript, so its platform-only code must be
		guarded with `#if php` or `#if sys` (wphx points at the import when it
		is not).
	**/
	static function editorPlugin(options:Null<Expr>, position:Position):Expr {
		final definition = macro({target: wordpresshx.WordPress.WordPressTarget.Plugin} : wordpresshx.WordPress.PluginDefinition);
		if (options == null) {
			return definition;
		}
		switch options.expr {
			case EObjectDecl(fields):
				editorPostTypeNames = [];
				editorPostTypeLabels = [];
				metaPanelPluginNames = new Map();
				for (field in fields) {
					if (field.field == "postTypes") {
						readEditorPostTypes(field.expr);
					}
					if (field.field == "blocks") {
						declareEditorBlocks(field.expr);
					}
				}
				// The block script and the editor extensions script are two compiles: each reads only its own list.
				final list = isExtensionsCompile() ? "editor" : "blocks";
				for (field in fields) {
					if (field.field == list) {
						list == "blocks" ? collectBlocks(field.expr) : collectEditor(field.expr);
					}
				}
			case _:
		}
		return definition;
	}

	/**
		Give the Gutenberg block builder the name of every block of `blocks`,
		by its attributes class (`BlockReferences.declare`), before any block
		is typed: a block reference in `parent`, `ancestor` or
		`allowedBlocks`, or in the `template` of a view, may name a block that
		the list declares later. Each name is the `name` literal or the name
		that `blockName` derives. Every editor compile reads them, as views
		with templates may be typed in each. An entry that does not type yet
		is left out, and `collectBlock` reports it; so is one whose class is
		under a display request's cursor.
	**/
	static function declareEditorBlocks(expression:Expr):Void {
		final entries = switch unwrapped(expression).expr {
			case EArrayDecl(values): values;
			case _: return;
		};
		final slug = Context.definedValue("wordpress-hx-project-id");
		final pairs:Array<Expr> = [];
		for (entry in entries) {
			final arguments = switch unwrapped(entry).expr {
				case ECall({expr: EField(_, "dynamicBlock" | "staticBlock")}, arguments) if (arguments.length > 0): arguments;
				case _: continue;
			};
			final attributes = arguments[0];
			if (attributes.expr.match(EDisplay(_, _))) {
				continue;
			}
			final owner = try {
				switch unwrap(Context.typeExpr(attributes)).expr {
					case TTypeExpr(TClassDecl(reference)): reference.get();
					case _: null;
				}
			} catch (_:Error) {
				null;
			};
			if (owner == null) {
				continue;
			}
			var name = slug == null ? null : derivedBlockName(slug, owner.name);
			switch arguments.length > 1 ? arguments[1].expr : null {
				case EObjectDecl(fields):
					for (field in fields) {
						switch [field.field, field.expr.expr] {
							case ["name", EConst(CString(value, _))]: name = value;
							case _:
						}
					}
				case _:
			}
			if (name != null) {
				pairs.push(macro [$v{owner.pack.concat([owner.name]).join(".")}, $v{name}]);
			}
		}
		final declared:Expr = {expr: EArrayDecl(pairs), pos: expression.pos};
		Context.typeExpr(macro wordpress.hx.gutenberg.block._internal.BlockReferences.declare($declared));
	}

	/**
		Whether this editor compile builds the editor extensions script (the
		`editor` entries) rather than the block script (the `blocks`).
	**/
	static function isExtensionsCompile():Bool {
		return Context.defined("wordpress-hx-editor-extensions");
	}

	/** A block's stylesheet in the plugin, beside its `block.json`. */
	static inline final BLOCK_STYLE = "style.css";

	/** The editor and front-end compiles both use the checked server plan's decision. */
	static inline final SPLIT_VIEWS = "wordpress-hx-split-views";

	/** A block declaration to show in a fix. */
	static inline final BLOCK_EXAMPLE = "Blocks.staticBlock(Note, {title: \"Note\", category: Text, edit: NoteViews.edit, save: NoteViews.save})";

	static function collectBlocks(expression:Expr):Array<Collected<PluginBlock>> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _:
				final written = PluginError.quote(ExprTools.toString(expression));
				PluginErrors.ListNotArrayLiteral.fail("`blocks` is `" + written + "`, not an array literal", "blocks", "blocks: [" + BLOCK_EXAMPLE + "]",
					expression.pos);
		};
		final blocks:Array<Collected<PluginBlock>> = [];
		for (entry in entries) {
			// One report for both refusals: an entry that is not such a call, and one that types without collecting exactly one.
			final before = blocks.length;
			if (isBlockCall(entry)) {
				blockCollection = blocks;
				final typed = Context.typeExpr(entry);
				blockCollection = null;
				// In a display request, an entry that is still being typed types as written and collects nothing (`collectBlock`).
				if (isDisplayRequest() || blocks.length == before + 1 && isBlockMarker(typed)) {
					continue;
				}
			}
			PluginErrors.ListEntryNotDeclaration.fail("`blocks` entry `"
				+ PluginError.quote(ExprTools.toString(entry))
				+ "` is not a `Blocks.dynamicBlock` or `Blocks.staticBlock` call",
				BLOCK_EXAMPLE, entry.pos);
		}
		return blocks;
	}

	static function isBlockCall(expression:Expr):Bool {
		return switch expression.expr {
			case EParenthesis(inner): isBlockCall(inner);
			case ECall({expr: EField(_, "dynamicBlock" | "staticBlock")}, _): true;
			case _: false;
		};
	}

	static function isBlockMarker(expression:TypedExpr):Bool {
		return switch expression.expr {
			case TParenthesis(inner): isBlockMarker(inner);
			case TField(_, FStatic(owner, field)): isApiType(owner.get().module, owner.get().name, "BlockRegistration") && field.get().name == "collected";
			case _: false;
		};
	}

	/**
		`Blocks.deprecated` typed as a macro call, which is outside the
		`deprecations` of a `Blocks.staticBlock`: the editor compile replaces
		each call there before typing (`deprecationsForBuilder`). In a display
		request, where `deprecations` is typed as written, it types its
		arguments.
	**/
	public static function deprecatedOutsideBlock(attributes:Null<Expr>, options:Null<Expr>):Expr {
		if (isDisplayRequest()) {
			return displayed([attributes, options], macro null);
		}
		return
			PluginErrors.DeprecatedOutsideStaticBlock.fail("`Blocks.deprecated` is called outside the `deprecations` of a `Blocks.staticBlock`, so it describes no block",
				Context.currentPos());
	}

	/**
		One `Blocks.dynamicBlock` or `Blocks.staticBlock` call. Both compiles
		read the attributes class and derive the name. The server compile also
		reads the attributes as a record and the render function; the editor
		compile reads the views and the metadata and leaves `block.json` and
		the browser registration to the Gutenberg block builder.
	**/
	public static function collectBlock(isDynamic:Bool, attributesExpr:Null<Expr>, optionsExpr:Null<Expr>):Expr {
		final deprecations = deprecationCalls(optionsExpr);
		if (isDisplayRequest() && (!isEditorCompile() || isOmitted(optionsExpr))) {
			// What the server compile owns: the attributes classes, of the block and of its earlier saved forms, and the server
			// functions. The editor compile types the rest, except in an entry without options yet, which it also types as
			// written: its checks would refuse the entry before reaching the cursor. A deprecation without options yet is left
			// to `editorRegistration`, so that the rest of its block is still typed through the Gutenberg builder.
			final earlier = [
				for (deprecation in deprecations)
					if (deprecation.arguments.length > 0) deprecation.arguments[0]
			];
			return displayed([attributesExpr].concat(optionValues(optionsExpr, ["context", "render", "load"])).concat(earlier),
				macro wordpresshx.WordPress.BlockRegistration.collected);
		}
		final label = isDynamic ? "Blocks.dynamicBlock" : "Blocks.staticBlock";
		final blocks = blockCollection;
		if (blocks == null) {
			PluginErrors.DeclarationOutsideList.fail("`" + label + "` is called outside the `blocks` of `WordPress.plugin`, so it registers no block", label,
				"blocks", Context.currentPos());
		}
		refuseEmptyCall(label, [attributesExpr, optionsExpr], label + "(Card, " + blockOptionsExample("Card", isDynamic) + ")");
		// The attributes class as written, which names the views in a fix.
		final className = writtenName(attributesExpr, "Card");
		if (isOmitted(optionsExpr)) {
			PluginErrors.OptionsLeftOut.fail("`"
				+ label
				+ "` is called without options", label
				+ "(" // An attributes class written as `null` names none.
				+ (isNullLiteral(attributesExpr) ? className : PluginError.quote(ExprTools.toString(attributesExpr)))
				+ ", "
				+ blockOptionsExample(className, isDynamic)
				+ ")", Context.currentPos());
		}
		final fields = blockOptionFields(optionsExpr, label, isDynamic, className);
		final misplacedReasons = isDynamic ? [
			"save" => "WordPress renders a dynamic block on every page view, so it saves no HTML",
			"deprecations" => "WordPress renders a dynamic block on every page view, so it saves no HTML"
		] : [
			"load" => "a static block shows the HTML that its save view stored in the post, so the server reads no data for it",
			"render" => "a static block shows the HTML that its save view stored in the post",
			"context" => "a static block shows the HTML that its save view stored in the post, so no render function receives a context"
			];
		for (option in (isDynamic ? ["save", "deprecations"] : ["load", "render", "context"])) {
			final misplaced = fields.get(option);
			if (misplaced != null) {
				PluginErrors.OptionOfOtherBlockKind.fail("`" + label + "` sets `" + option + "`, but " + misplacedReasons.get(option), option, misplaced.pos);
			}
		}
		final usesContext = fields.get("usesContext");
		if (usesContext != null) {
			// block.json's usesContext comes from the context class, so that the render function receives each value typed.
			PluginErrors.UsesContextWritten.fail("`" + label + "` sets `usesContext`, which wphx writes from the block's context class",
				className + "Context", usesContext.pos);
		}
		final required = [
			"edit" => "the view that the editor shows",
			"render" => "the markup function that writes the block's HTML",
			"save" => "the view that writes the HTML stored in the post"
		];
		for (option in ["edit"].concat((isDynamic ? ["render"] : ["save"]))) {
			if (!fields.exists(option)) {
				PluginErrors.OptionMissing.fail("`"
					+ label
					+ "` sets no `"
					+ option
					+ "`, "
					+ required.get(option), option,
					option
					+ ": "
					+ className
					+ "Views."
					+ option, optionsExpr.pos);
			}
		}
		final owner = blockAttributesClass(attributesExpr, label, isDynamic);
		final nameExpr = fields.get("name");
		final name = blockName(owner, attributesExpr, nameExpr, label);
		final namePosition = nameExpr == null ? attributesExpr.pos : nameExpr.pos;
		final directory = blockDirectory(name);
		for (existing in blocks) {
			if (existing.value.name == name) {
				PluginErrors.BlockNameTaken.fail("Two blocks are named `" + name + "`, and WordPress registers one block per name",
					freeBlockName(blocks, name), namePosition);
			}
			if (blockDirectory(existing.value.name) == directory) {
				PluginErrors.BlockNameTaken.fail("Blocks `" + existing.value.name + "` and `" + name + "` both end in `" + directory
					+ "`, which names the block's directory `blocks/" + directory + "`",
					freeBlockName(blocks, name), namePosition);
			}
		}
		if (!isDynamic && !isDisplayRequest()) {
			refuseUnwrittenDeprecations(deprecations, className);
		}
		final contextExpr = fields.get("context");
		final contextOwner = contextExpr == null ? null : blockContextClass(contextExpr, label, owner);
		final context:Null<PluginBlockContext> = contextOwner == null ? null : {
			className: contextOwner.pack.concat([contextOwner.name]).join("."),
			fields: contextFields(contextOwner)
		};
		final styleExpr = fields.get("style");
		final style = styleExpr == null ? null : blockStylesheet(styleExpr, name);
		final viewExpr = fields.get("viewScript");
		final viewScript = viewExpr == null ? null : editorMember(viewExpr, name, OnLoad, "`" + name + "` view script function").path;
		var attributes:Array<PluginHookParameter> = [];
		var render:Null<PluginRenderCall> = null;
		if (isViewCompile()) {
			if (viewExpr != null) {
				final call = Context.storeTypedExpr(Context.typeExpr(macro @:pos(viewExpr.pos) ($viewExpr : () -> Void)()));
				if (Context.defined(SPLIT_VIEWS)) {
					viewEntry(call, viewPlan.length, viewExpr.pos);
				} else {
					editorBlocks.push(call);
				}
				viewPlan.push(name + " " + viewScript);
			}
		} else if (isEditorCompile()) {
			if (viewExpr != null) {
				// The block script does not run it, but its type is checked where the block declares it.
				Context.typeExpr(macro @:pos(viewExpr.pos) ($viewExpr : () -> Void));
			}
			if (!isDynamic) {
				checkAttributeSets(owner);
			}
			editorBlocks.push(editorRegistration(isDynamic, name, owner, attributesExpr, nameExpr, fields, optionsExpr,
				context == null ? null : {owner: contextOwner, fields: context.fields}));
		} else if (isDynamic) {
			attributes = recordFields(owner);
			render = renderCall(fields.get("render"), owner, name, fields.get("load"), contextOwner);
			final method = PhpTargetRules.adapterMethodKey(PhpTargetRules.renderMethod(name));
			for (existing in blocks) {
				if (existing.value.render != null
					&& PhpTargetRules.adapterMethodKey(PhpTargetRules.renderMethod(existing.value.name)) == method) {
					PluginErrors.BlockNameTaken.fail("The dynamic blocks `"
						+ existing.value.name
						+ "` and `"
						+ name
						+ "` would both be rendered by the method `"
						+ PhpTargetRules.renderMethod(name)
						+ "` of the generated PHP, which ignores letter case in method names",
						freeBlockName(blocks, name), namePosition);
				}
			}
		}
		blocks.push({
			value: {
				name: name,
				attributes: owner.pack.concat([owner.name]).join("."),
				fields: attributes,
				render: render,
				context: context,
				style: style,
				viewScript: viewScript,
				location: sourceLocation(attributesExpr.pos)
			},
			position: namePosition
		});
		return macro wordpresshx.WordPress.BlockRegistration.collected;
	}

	/**
		One module per block lets webpack follow just that block's imports.
		The CLI checks and bundles each generated module as an entry. Its
		initializer runs once even when the page has several instances of its
		block. Keep it since the combined main no longer calls these functions.
	**/
	static function viewEntry(call:Expr, index:Int, position:Position):Void {
		final name = "BlockView" + index;
		final entry = macro class BlockView {
			static function __init__():Void {
				$call;
			}
		};
		entry.meta = [{name: ":keep", pos: position}];
		entry.pack = ["wordpresshx"];
		entry.name = name;
		entry.pos = position;
		Context.defineType(entry);
		Context.getType("wordpresshx." + name);
	}

	/** The front-end compile types only the blocks' view scripts. */
	static function isViewCompile():Bool {
		return Context.defined("wordpress-hx-block-views");
	}

	/**
		A dynamic block's context class (`context`): a class outside the
		editor and markup packages, which both compiles type, as they type
		the attributes class.
	**/
	static function blockContextClass(expression:Expr, label:String, attributesOwner:ClassType, option:String = "context"):ClassType {
		final owner = switch unwrap(Context.typeExpr(expression)).expr {
			case TTypeExpr(TClassDecl(reference)): reference.get();
			case _:
				final problem = "`"
					+ label
					+ "` `"
					+ option
					+ "` is `"
					+ PluginError.quote(ExprTools.toString(expression))
					+ "`, not the name of a class";
				PluginErrors.NotAClass.fail(problem, option + ": " + attributesOwner.name + "Context", expression.pos);
		};
		final path = owner.pack.concat([owner.name]).join(".");
		final subject = "Context class `" + path + "` of `" + label + "`";
		final stub = stubModule(owner);
		if (stub != null) {
			final pack = Lambda.find(stubbedPackages, candidate -> StringTools.startsWith(stub, candidate + ".")) ?? owner.pack.join(".");
			if (isEditorCompile()) {
				PluginErrors.CallbackInMarkupPackage.fail(subject + " is in the markup package `" + pack + "`, which the browser code cannot use", path, pack,
					expression.pos);
			}
			PluginErrors.CallbackInEditorPackage.fail(subject + " is in the editor package `" + pack + "`, which runs in the browser", path, pack,
				expression.pos);
		}
		if (!isEditorCompile() && inMarkupPackage(path)) {
			final markup = markupPackage() ?? defaultMarkupPackage();
			PluginErrors.CallbackInMarkupPackage.fail(subject + " is in the markup package `" + markup + "`, which the browser code cannot use", path, markup,
				expression.pos);
		}
		return owner;
	}

	/**
		The fields of a block's context class, each with its type and the
		default that the render function receives when WordPress gives no
		value of that name. The class follows the rules of an attributes
		class (`recordFields`). A provider also needs a stored attribute
		of the same name and type for each key.
	**/
	static function contextFields(owner:ClassType, ?provider:ClassType):Array<PluginContextField> {
		final checked = recordFields(owner, "Context class", "Context field", false);
		final declared = owner.fields.get();
		for (parameter in checked) {
			final field = Lambda.find(declared, candidate -> candidate.name == parameter.name);
			final role = "Context field `" + PluginError.quote(owner.name + "." + parameter.name) + "`";
			final core = coreContextValue(parameter.name);
			if (core == null) {
				continue;
			}
			if (core.name != parameter.name) {
				PluginErrors.CoreContextName.fail(role + " is not WordPress's context value `" + core.name + "`, which WordPress gives under that name only",
					parameter.name, core.name, field.pos);
			}
			if (core.type != parameter.type) {
				PluginErrors.RecordFieldType.fail(role
					+ " has type `"
					+ PluginError.typeText(field.type)
					+ "`, but WordPress gives `"
					+ core.name
					+ "` as "
					+ (core.type == HookInt ? "an `Int`" : "a `String`"),
					parameter.name, "`"
					+ core.type
					+ "`", field.pos);
			}
		}
		final keys = new Map<String, Bool>();
		return [
			for (parameter in checked) {
				final field = Lambda.find(declared, candidate -> candidate.name == parameter.name);
				final role = "Context field `" + PluginError.quote(owner.name + "." + field.name) + "`";
				final key = metaText(field, ":key", role, "acme/tone");
				if (key != null) {
					final pos = metaPosition(field, ":key");
					if (coreContextValue(field.name) != null) {
						PluginErrors.CoreContextKey.fail(role + " already names a WordPress context value", pos);
					}
					if (!PluginPlanRules.validBlockName(key)) {
						PluginErrors.ContextKey.fail(role + " has the invalid key `" + PluginError.quote(key) + "`", pos);
					}
					if (keys.exists(key)) {
						PluginErrors.ContextKey.fail(role + " repeats the key `" + key + "`", pos);
					}
					keys.set(key, true);
				}
				if (provider != null) {
					if (key == null) {
						PluginErrors.ContextKey.fail(role + " has no `@:key` for `providesContext`", field.pos);
					}
					if (!hasContextAttribute(provider, parameter)) {
						PluginErrors.ContextAttribute.fail(role + " has no matching stored attribute in `" + provider.name + "`", field.name, parameter.type,
							field.pos);
					}
				}
				final initializer = unwrap(field.expr());
				final value:PluginContextValue = switch [parameter.type, initializer.expr] {
					case [HookString, TConst(TString(text))]: ContextString(text);
					case [HookInt, TConst(TInt(number))]: ContextInt(number);
					case [HookBool, TConst(TBool(flag))]: ContextBool(flag);
					case _: PluginErrors.RecordDefaultNotConstant.fail("The default of context field `"
							+ PluginError.quote(owner.name + "." + field.name)
							+ "` is `"
							+ PluginError.quote(TypedExprTools.toString(field.expr(), true))
							+ "`, not a literal of its type",
							field.name, parameter.type == HookBool ? "false" : parameter.type == HookInt ? "0" : "\"\"", field.pos);
				};
				{name: parameter.name, key: key, value: value};
			}
		];
	}

	/**
		Only attributes saved in the block comment can provide the same
		value in the editor and on the server. Gutenberg checks the rest
		of the attribute declaration when registering the block.
	**/
	static function hasContextAttribute(provider:ClassType, parameter:PluginHookParameter):Bool {
		final attribute = Lambda.find(provider.fields.get(), field -> field.name == parameter.name);
		if (attribute == null || !attribute.isPublic || attribute.meta.has(":wpSource")) {
			return false;
		}
		final local = Lambda.exists(attribute.meta.extract(":wpRole"), role -> role.params.length == 1
			&& writtenName(role.params[0], "") == "Local");
		return !local && exactly(attribute.type, type -> markupParameterType(type) == parameter.type);
	}

	/**
		The context values that WordPress itself gives blocks, with their
		types: `render_block()` gives `postId` and `postType` of the current
		post, as the Post Template block of a Query Loop gives those of each
		item, and the Query Loop block gives its `queryId`. A context field of
		such a name must have its type, and one named nearly so (`postID`,
		`post_id`) is refused, since WordPress would never fill it.
	**/
	static final CORE_CONTEXT:Array<{name:String, type:PluginHookValue}> = [
		{name: "postId", type: HookInt},
		{name: "postType", type: HookString},
		{name: "queryId", type: HookInt}
	];

	/** WordPress's own context value that `name` is, or is nearly (`postID`, `post_id`); null for any other name. */
	static function coreContextValue(name:String):Null<{name:String, type:PluginHookValue}> {
		return Lambda.find(CORE_CONTEXT, value -> value.name.toLowerCase() == StringTools.replace(name, "_", "").toLowerCase());
	}

	/**
		A block's stylesheet (`style`): a string literal naming a `.css` file
		by its path from the project root, inside one of the project's asset
		roots (`-D wordpress-hx-asset-roots`), such as `assets/card.css`. The
		typing compile, which runs in the project root, also checks that the
		file exists; the compiles that wphx runs elsewhere, without the asset
		roots, check only the path's form. wphx checks the file again and
		publishes it as the block's `style.css`.
	**/
	static function blockStylesheet(expression:Expr, block:String):String {
		final declared = Context.definedValue("wordpress-hx-asset-roots");
		final roots = (declared ?? "").split(",").filter(root -> root.length > 0);
		final example = (roots.length > 0 ? roots[0] : "assets") + "/" + blockDirectory(block) + ".css";
		final path = switch expression.expr {
			case EConst(CString(text, _)): text;
			case _:
				PluginErrors.NotStringLiteral.fail("`" + block + "` `style` is `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not a string literal", "\"" + example + "\"",
					expression.pos);
		};
		final problem = "`" + block + "` `style` is `" + PluginError.quote(path) + "`, ";
		if (StringTools.startsWith(path, "file:")) {
			PluginErrors.BlockStylesheet.fail(problem + "a `block.json` file reference; write the path from the project root, not `file:`", example,
				expression.pos);
		}
		if (!PluginPlanRules.validAssetPath(path) || !StringTools.endsWith(path, ".css")) {
			PluginErrors.BlockStylesheet.fail(problem + "which is not a relative path of a `.css` file", example, expression.pos);
		}
		if (declared != null && !Lambda.exists(roots, root -> StringTools.startsWith(path, root + "/"))) {
			final listed = roots.length == 0 ? "the project's asset roots, and `wordpress-hx.json` lists none" : "the asset roots `"
				+ roots.join("`, `")
				+ "`";
			PluginErrors.BlockStylesheet.fail(problem + "which is outside " + listed, example, expression.pos);
		}
		if (declared != null && !isEditorCompile() && !isDisplayRequest()) {
			// Only the server compile runs in the project root; a changed file types the entry point again.
			if (!projectFile(path)) {
				refuseOtherLetterCase(problem, path, expression.pos);
				PluginErrors.BlockStylesheet.fail(problem + "which is not a file", example, expression.pos);
			}
			Context.registerModuleDependency(Context.getLocalModule(), FileSystem.fullPath(path));
		}
		return path;
	}

	/** The example that the errors of `externPhp` show. */
	static inline final EXTERN_PHP_EXAMPLE = "../old-shop/old-shop.php";

	/**
		The `externPhp` option: string literals, each the path of a `.php` file
		from the project root, which may lead out of the project. As for a
		stylesheet, the typing compile, which runs in the project root, also
		checks that the file exists.
	**/
	static function collectExternPhp(expression:Expr):Array<String> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: PluginErrors.ListNotArrayLiteral.fail("`externPhp` is `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not an array literal",
					"externPhp", "externPhp: [\"" + EXTERN_PHP_EXAMPLE + "\"]", expression.pos);
		}
		return [
			for (entry in entries) {
				final path = switch entry.expr {
					case EConst(CString(text, _)): text;
					case _: PluginErrors.NotStringLiteral.fail("An entry of `externPhp` is `" + PluginError.quote(ExprTools.toString(entry))
							+ "`, not a string literal",
							"\"" + EXTERN_PHP_EXAMPLE + "\"", entry.pos);
				};
				final problem = "`externPhp` names `" + PluginError.quote(path) + "`, ";
				if (!PluginPlanRules.validExternPhpPath(path)) {
					PluginErrors.ExternPhpFile.fail(problem + "which is not a path of a `.php` file from the project root", EXTERN_PHP_EXAMPLE, entry.pos);
				}
				if (Context.defined("wordpress-hx-asset-roots") && !isEditorCompile() && !isDisplayRequest()) {
					final outside = PluginPlanRules.leadingParents(path);
					final root = outside == "" ? "." : outside.substr(0, outside.length - 1);
					final inside = path.substr(outside.length);
					if (!projectFile(inside, root)) {
						refuseOtherLetterCase(problem, inside, entry.pos, root);
						PluginErrors.ExternPhpFile.fail(problem + "which is not a file", EXTERN_PHP_EXAMPLE, entry.pos);
					}
				}
				path;
			}
		];
	}

	/**
		Whether `path`, from the project root (the working directory of the
		compiles that check project files), names a file through directories,
		each name with its exact letter case: a file system that ignores case,
		as macOS and Windows do by default, would accept `Card.css` for
		`card.css`, which wphx's plan reader and a build on Linux then refuse.
		A compile that runs elsewhere gives the project root as `root`.
	**/
	static function projectFile(path:String, root = "."):Bool {
		final parts = path.split("/");
		var current = root;
		for (index in 0...parts.length) {
			if (!FileSystem.isDirectory(current) || FileSystem.readDirectory(current).indexOf(parts[index]) < 0) {
				return false;
			}
			current = current + "/" + parts[index];
		}
		return !FileSystem.isDirectory(current);
	}

	/**
		Stop with `WPHX7064` when `path`, which `projectFile` refused, names
		one project file apart from letter case. On a file system that ignores
		case, as macOS and Windows do by default, the author sees that file, so
		"not a file" would mislead; the report names the file as it is on
		disk. `problem` starts the report, such as "`stylesheet` is `x`, ".
	**/
	static function refuseOtherLetterCase(problem:String, path:String, position:Position, root = "."):Void {
		final onDisk = namedOnDisk(path, root);
		if (onDisk != null) {
			final named = root == "." ? onDisk : root + "/" + onDisk;
			PluginErrors.PathLetterCase.fail(problem
				+ "which is named `"
				+ PluginError.quote(named)
				+ "` on disk; wphx requires the exact letter case, as Linux does",
				PluginError.quote(named), position);
		}
	}

	/**
		The path of the one project file that `path` names when letter case is
		ignored, each name as the directory lists it; null when there is no
		such file, or more than one, which a file system that tells case apart
		can hold.
	**/
	static function namedOnDisk(path:String, root = "."):Null<String> {
		final named = [];
		var current = root;
		for (part in path.split("/")) {
			if (!FileSystem.isDirectory(current)) {
				return null;
			}
			final entries = FileSystem.readDirectory(current);
			final matches = entries.indexOf(part) >= 0 ? [part] : entries.filter(entry -> entry.toLowerCase() == part.toLowerCase());
			if (matches.length != 1) {
				return null;
			}
			named.push(matches[0]);
			current = current + "/" + matches[0];
		}
		return FileSystem.isDirectory(current) ? null : named.join("/");
	}

	/** The last name in `expression` as written, such as `Card` in `blocks.Card`, or `fallback` when it is no name. */
	static function writtenName(expression:Expr, fallback:String):String {
		return switch expression.expr {
			case EConst(CIdent("null")): fallback;
			case EConst(CIdent(name)) | EField(_, name): name;
			case EParenthesis(inner): writtenName(inner, fallback);
			case _: fallback;
		};
	}

	/** The part of a block name after its `/`, which names the block's directory. */
	static function blockDirectory(name:String):String {
		return name.substr(name.indexOf("/") + 1);
	}

	/**
		A name to suggest for a block whose name `name` collides with one of
		`blocks`: `name` and `-2`, `-3` and so on, the first whose directory
		and render method no block of `blocks` has.
	**/
	static function freeBlockName(blocks:Array<Collected<PluginBlock>>, name:String):String {
		final renderKey = (candidate:String) -> PhpTargetRules.adapterMethodKey(PhpTargetRules.renderMethod(candidate));
		final taken = (candidate:String) -> Lambda.exists(blocks,
			existing -> blockDirectory(existing.value.name) == blockDirectory(candidate)
				|| renderKey(existing.value.name) == renderKey(candidate));
		var number = 2;
		while (taken(name + "-" + number)) {
			number++;
		}
		return name + "-" + number;
	}

	/**
		The block's attributes class. The server reads a dynamic block's
		attributes as a record, so that class is typed by both compiles and
		must live outside the editor and markup packages; a static block's is
		read only by the editor compile, which needs it outside the markup
		package, and the server compile reads only its name.
	**/
	static function blockAttributesClass(expression:Expr, label:String, isDynamic:Bool):ClassType {
		final owner = switch unwrap(Context.typeExpr(expression)).expr {
			case TTypeExpr(TClassDecl(reference)): reference.get();
			case _:
				final problem = "`" + label + "` is given `" + PluginError.quote(ExprTools.toString(expression)) + "`, not the name of a class";
				PluginErrors.NotAClass.fail(problem, label + "(Card, {title: \"Card\"})", expression.pos);
		};
		final path = owner.pack.concat([owner.name]).join(".");
		final stub = stubModule(owner);
		final subject = "Attributes class `" + path + "` of `" + label + "`";
		if (stub != null && (isEditorCompile() || isDynamic)) {
			// The browser code sees the markup package as stand-ins, and the server code the editor package.
			final pack = Lambda.find(stubbedPackages, candidate -> StringTools.startsWith(stub, candidate + ".")) ?? owner.pack.join(".");
			if (isEditorCompile()) {
				PluginErrors.CallbackInMarkupPackage.fail(subject + " is in the markup package `" + pack + "`, which the browser code cannot use", path, pack,
					expression.pos);
			}
			PluginErrors.CallbackInEditorPackage.fail(subject + " is in the editor package `" + pack + "`, which runs in the browser", path, pack,
				expression.pos);
		}
		if (!isEditorCompile() && inMarkupPackage(path)) {
			final markup = markupPackage() ?? defaultMarkupPackage();
			PluginErrors.CallbackInMarkupPackage.fail(subject + " is in the markup package `" + markup + "`, which the browser code cannot use", path, markup,
				expression.pos);
		}
		return owner;
	}

	/** The options of a block declaration by name; `className` is its attributes class as written, for a fix. */
	static function blockOptionFields(expression:Expr, label:String, isDynamic:Bool, className:String):Map<String, Expr> {
		final fields = new Map<String, Expr>();
		switch expression.expr {
			case EObjectDecl(entries):
				for (entry in entries) {
					if (fields.exists(entry.field)) {
						PluginErrors.OptionTwice.fail("`" + label + "` sets `" + entry.field + "` twice", entry.field, entry.expr.pos);
					}
					fields.set(entry.field, entry.expr);
				}
			case _:
				PluginErrors.OptionsNotObject.fail("`" + label + "` options are `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not an object literal",
					blockOptionsExample(className, isDynamic), expression.pos);
		}
		return fields;
	}

	/** The options of a block whose attributes class is named `className`, to show in a fix. */
	static function blockOptionsExample(className:String, isDynamic:Bool):String {
		final views = className + "Views";
		return "{title: \""
			+ className
			+ "\", category: "
			+ (isDynamic ? "Widgets" : "Text")
			+ ", edit: "
			+ views
			+ ".edit, "
			+ (isDynamic ? "render: " + views + ".render}" : "save: " + views + ".save}");
	}

	/**
		The `Blocks.deprecated` calls in the `deprecations` of `options`, an
		object literal, each with its arguments as written; none for options
		of another shape. Only the editor compile reads them otherwise, through
		the Gutenberg builder.
	**/
	static function deprecationCalls(options:Null<Expr>):Array<{call:Expr, arguments:Array<Expr>}> {
		final calls:Array<{call:Expr, arguments:Array<Expr>}> = [];
		for (deprecations in optionValues(options, ["deprecations"])) {
			switch deprecations == null ? null : deprecations.expr {
				case EArrayDecl(values):
					for (value in values) {
						switch value.expr {
							case ECall({expr: EField(_, "deprecated")}, arguments):
								calls.push({call: value, arguments: arguments});
							case _:
						}
					}
				case _:
			}
		}
		return calls;
	}

	/**
		Refuse a `Blocks.deprecated` entry of a static block's `deprecations`
		that leaves out its arguments or its options; `className` is the
		block's attributes class as written, for a fix. Both compiles check
		this, so that a build names the missing argument with its code, as it
		does for the block itself, and not with the Gutenberg builder's own
		message in the editor compile alone. An entry is not a macro call
		here, so a left-out argument is one that is not written. Options
		that are written but are not an object literal, such as `null`, are
		refused as a block's are (`blockOptionFields`). A display request skips
		this check, as the server compile skips every check in one.
	**/
	static function refuseUnwrittenDeprecations(deprecations:Array<{call:Expr, arguments:Array<Expr>}>, className:String):Void {
		for (deprecation in deprecations) {
			final arguments = deprecation.arguments;
			if (arguments.length == 0) {
				final earlier = "Old" + className;
				PluginErrors.DeclarationWithoutArguments.fail("`Blocks.deprecated` is called without arguments",
					"Blocks.deprecated("
					+ earlier
					+ ", "
					+ deprecationOptionsExample(earlier)
					+ ")", deprecation.call.pos);
			}
			if (arguments.length == 1) {
				PluginErrors.OptionsLeftOut.fail("`Blocks.deprecated` is called without options",
					"Blocks.deprecated("
					+ PluginError.quote(ExprTools.toString(arguments[0]))
					+ ", "
					+ deprecationOptionsExample(writtenName(arguments[0], "Old" + className))
					+ ")",
					deprecation.call.pos);
			}
			switch arguments[1].expr {
				case EObjectDecl(_):
				case _:
					PluginErrors.OptionsNotObject.fail("`Blocks.deprecated` options are `" + PluginError.quote(ExprTools.toString(arguments[1]))
						+ "`, not an object literal",
						deprecationOptionsExample(writtenName(arguments[0], "Old" + className)), arguments[1].pos);
			}
		}
	}

	/** The options of a `Blocks.deprecated` entry whose attributes class is named `className`, to show in a fix. */
	static function deprecationOptionsExample(className:String):String {
		final views = className + "Views";
		return "{version: \"1.0.0\", save: " + views + ".save, migrate: " + views + ".migrate}";
	}

	/**
		The block's name: `name` when given, otherwise the plugin slug and the
		attributes class name in lowercase words joined by hyphens.
	**/
	static function blockName(owner:ClassType, attributesExpr:Expr, nameExpr:Null<Expr>, label:String):String {
		// A valid name in a namespace other than `core`, for a fix.
		final suggested = () -> {
			final slug = requiredDefine("wordpress-hx-project-id", attributesExpr.pos);
			PluginPlanRules.suggestedBlockName(slug == "core" ? "core-blocks" : slug, owner.name);
		};
		if (nameExpr != null) {
			final value = switch nameExpr.expr {
				case EConst(CString(text, _)): text;
				case _:
					PluginErrors.NotStringLiteral.fail("`" + label + "` `name` is `" + PluginError.quote(ExprTools.toString(nameExpr))
						+ "`, not a string literal",
						"name: \"" + suggested() + "\"", nameExpr.pos);
			};
			if (!PluginPlanRules.validBlockName(value)) {
				final lower = value.toLowerCase();
				PluginErrors.InvalidBlockName.fail("`" + label + "` name `" + PluginError.quote(value) + "` " +
					blockNameRule(value), PluginPlanRules.validBlockName(lower) && !StringTools.startsWith(lower, "core/") ? lower : suggested(),
					nameExpr.pos);
			}
			if (StringTools.startsWith(value, "core/")) {
				PluginErrors.CoreBlockNamespace.fail("`"
					+ label
					+ "` name `"
					+ value
					+ "` is in the namespace `core`, which belongs to WordPress's own blocks", suggested(), nameExpr.pos);
			}
			return value;
		}
		final slug = requiredDefine("wordpress-hx-project-id", attributesExpr.pos);
		final value = derivedBlockName(slug, owner.name);
		final derived = "`" + label + "` would name the block `" + PluginError.quote(value) + "` from the plugin slug `" + slug + "` and the class `"
			+ owner.name + "`";
		if (slug == "core") {
			PluginErrors.CoreBlockNamespace.fail(derived + ", but the namespace `core` belongs to WordPress's own blocks", suggested(), attributesExpr.pos);
		}
		if (!PluginPlanRules.validBlockName(value)) {
			PluginErrors.InvalidBlockName.fail(derived + ", and that name " + blockNameRule(value), suggested(), attributesExpr.pos);
		}
		return value;
	}

	/** The block name that a block without `name` gets: the plugin slug and its attributes class's name in lowercase words. */
	static function derivedBlockName(slug:String, className:String):String {
		return slug + "/" + PluginPlanRules.blockSlug(className);
	}

	/**
		Which part of the block name rule `value` breaks: one `/` between a
		namespace and a name, each a lowercase letter followed by lowercase
		letters, digits or hyphens.
	**/
	static function blockNameRule(value:String):String {
		final parts = value.split("/");
		if (parts.length != 2) {
			return parts.length == 1 ? "has no `/`" : "has more than one `/`";
		}
		for (index in 0...value.length) {
			final character = value.charAt(index);
			if (!~/^[a-z0-9\/-]$/.match(character)) {
				return "has the character `" + PluginError.quote(character) + "`";
			}
		}
		for (part in parts) {
			if (part.length == 0) {
				return part == parts[0] ? "has nothing before the `/`" : "has nothing after the `/`";
			}
			if (!~/^[a-z]/.match(part)) {
				return "has the part `" + part + "`, which does not start with a lowercase letter";
			}
		}
		return "is not a valid block name";
	}

	/**
		A dynamic block's attributes as the record its render function takes:
		a `final` `@:structInit` class whose fields are the attributes, each
		`public final` `String`, `Int`, `Bool` or closed set (`closedSet`) with
		a constant initializer, its default. The editor writes only public fields to `block.json`,
		the generated adapter fills every field from the stored attributes,
		and in the browser `props.attributes` is a plain object, so anything
		else (a private field, a method, a value that WordPress input cannot
		safely fill) is refused here, at the declaration.

		A block's context class follows the same rules (`classNoun` and
		`fieldNoun` name it in a report), but takes no closed set. Its values are keys of an array in
		the generated PHP, not PHP variables (`locals` false), so only an
		attributes class's field names must not be the names of the adapter's
		own variables.
	**/
	static function recordFields(owner:ClassType, classNoun:String = "Attributes class", fieldNoun:String = "Attribute",
			locals:Bool = true):Array<PluginHookParameter> {
		final path = owner.pack.concat([owner.name]).join(".");
		final subject = classNoun + " `" + path + "`";
		if (owner.isExtern || owner.isInterface) {
			PluginErrors.RecordClassForm.fail(subject + (owner.isInterface ? " is an interface" : " is an `extern` class"), owner.name, owner.pos);
		}
		if (!owner.meta.has(":structInit")) {
			PluginErrors.RecordClassForm.fail(subject + " has no `@:structInit`, which gives it the constructor that builds the attributes", owner.name,
				owner.pos);
		}
		if (!owner.isFinal) {
			PluginErrors.RecordClassForm.fail(subject + " is not `final`", owner.name, owner.pos);
		}
		final parent = owner.superClass;
		if (parent != null) {
			final extended = parent.t.get();
			PluginErrors.RecordClassParent.fail(subject + " extends `" + extended.pack.concat([extended.name]).join(".") + "`", "extends " + extended.name,
				path, owner.pos);
		}
		if (owner.interfaces.length != 0) {
			final implemented = owner.interfaces[0].t.get();
			PluginErrors.RecordClassParent.fail(subject
				+ " implements `"
				+ implemented.pack.concat([implemented.name]).join(".")
				+ "`",
				"implements "
				+ implemented.name, path, owner.pos);
		}
		if (owner.params.length != 0) {
			final parameters = typeParameters(owner.params);
			PluginErrors.RecordClassParent.fail(subject + " has the type parameters `" + parameters + "`", parameters, path, owner.pos);
		}
		for (field in owner.statics.get()) {
			final holds = locals ? "an attributes class holds only the attributes" : "a context class holds only the context values";
			PluginErrors.RecordClassMember.fail(subject + " has the static member `" + field.name + "`, and " + holds, field.name, field.pos);
		}
		final fields = owner.fields.get().copy();
		fields.sort((left, right) -> Context.getPosInfos(left.pos).min - Context.getPosInfos(right.pos).min);
		final attributes:Array<PluginHookParameter> = [];
		for (field in fields) {
			final role = fieldNoun + " `" + PluginError.quote(owner.name + "." + field.name) + "`";
			final name = PluginError.quote(field.name);
			switch field.kind {
				case FMethod(_):
					PluginErrors.RecordClassMember.fail(subject
						+ " has the method `"
						+ field.name
						+
						(locals ? "`, and in the editor the attributes are a plain object without methods" : "`, and the render function receives the context as a plain record without methods"),
						name, field.pos);
				case FVar(AccNormal, AccCtor | AccNever) if (field.isFinal):
				case FVar(_, _):
					PluginErrors.RecordFieldNotPublicFinal.fail(role + " is not `final`", name, field.pos);
			}
			if (!field.isPublic) {
				PluginErrors.RecordFieldNotPublicFinal.fail(role + " is not `public`", name, field.pos);
			}
			// The generated PHP of the render function stores each attribute in a PHP variable of its name.
			if (locals && PhpTargetRules.isSuperglobal(field.name)) {
				PluginErrors.SuperglobalParameter.fail(role
					+ " has the name of the PHP superglobal `$"
					+ field.name
					+ "`, and the generated PHP stores each attribute in a variable of its name",
					name, variableName(field.name), field.pos);
			}
			if (locals && PhpTargetRules.BLOCK_RENDER_VARIABLES.indexOf(field.name) >= 0) {
				PluginErrors.AttributeNameTaken.fail(role
					+ " has the name of the variable `$"
					+ field.name
					+ "` that the generated PHP of the render function uses itself", name,
					variableName(field.name), field.pos);
			}
			final set = locals ? ClosedSet.of(field.type) : null;
			final words = set == null ? null : closedSet(set, role, field.pos);
			final type = set == null ? markupParameterType(field.type) : HookString;
			if (type == null || (set == null && !exactly(field.type, candidate -> markupParameterType(candidate) == type))) {
				final problem = role + " has type `" + PluginError.typeText(field.type) + "`, ";
				switch Context.follow(field.type) {
					case TEnum(reference, _) if (locals):
						PluginErrors.RecordFieldType.fail(problem
							+ "a Haxe `enum`, whose values are objects that a post cannot store", name,
							"`"
							+ reference.get().name
							+ "`, declared as `"
							+ closedSetExample(reference.get())
							+ "`", field.pos);
					case _:
						PluginErrors.RecordFieldType.fail(problem
							+
							(locals ? "which the server cannot check in what a post stores" : "which the server cannot check in what WordPress gives the block"),
							name, locals ? passedTypes(["an enum abstract over `String`"]) : passedTypes(), field.pos);
				}
			}
			// A default of the field's type, for a fix.
			final example = set != null ? constantExpression(set) : type == HookBool ? "false" : type == HookInt ? "0" : "\"\"";
			final initializer = field.expr();
			if (initializer == null) {
				PluginErrors.RecordFieldWithoutDefault.fail(role + " has no default", "public final " + name + " = " + example + ";", field.pos);
			}
			switch unwrap(initializer).expr {
				case TConst(TString(word)) if (words == null || words.indexOf(word) >= 0):
				case TConst(TInt(_) | TBool(_)):
				case _:
					final written = PluginError.quote(TypedExprTools.toString(initializer, true));
					final subjectField = fieldNoun.toLowerCase() + " `" + PluginError.quote(owner.name + "." + field.name) + "`";
					PluginErrors.RecordDefaultNotConstant.fail("The default of "
						+ subjectField
						+ " is `"
						+ written
						+ "`, not "
						+ (set == null ? "a literal or an inline constant" : "a constant of `" + ClosedSet.path(set) + "`"),
						name, example, initializer.pos);
			}
			attributes.push({name: field.name, type: type});
		}
		if (attributes.length == 0) {
			PluginErrors.RecordClassEmpty.fail(subject + " has no fields", path, locals ? "public final title = \"\";" : "public final postId = 0;", owner.pos);
		}
		return attributes;
	}

	/**
		The closed sets among the attributes of a static block, whose class
		only the editor compile reads, have the rules of `closedSet`, as an
		attribute or as the items of an array.
	**/
	static function checkAttributeSets(owner:ClassType):Void {
		for (field in owner.fields.get()) {
			final set = ClosedSet.of(switch Context.follow(field.type) {
				case TInst(_.get() => {pack: [], name: "Array"}, [item]): item;
				case _: field.type;
			});
			if (set != null) {
				closedSet(set, "Attribute `" + PluginError.quote(owner.name + "." + field.name) + "`", field.pos);
			}
		}
	}

	/**
		A name to suggest in place of `name`, a PHP superglobal or a variable
		of the generated PHP: its words in lowercase, joined in camel case,
		such as `globals` for `GLOBALS` and `blockAttributes` for
		`block_attributes`.
	**/
	static function variableName(name:String):String {
		final words = [for (word in name.toLowerCase().split("_")) if (word.length > 0) word];
		return words.length == 0 ? "value" : words[0] + [for (word in words.slice(1)) word.charAt(0).toUpperCase() + word.substr(1)].join("");
	}

	/**
		A dynamic block's render function: a public static function of the
		markup package that takes, in this order, the attributes record; the
		context record when the block declares a context class
		(`contextOwner`); the block's inner content when it takes a
		`BlockContent`; the result of the block's loader when it has one
		(`loadExpr`); then settings classes; and returns `ServerMarkup`.
	**/
	static function renderCall(expression:Expr, owner:ClassType, block:String, loadExpr:Null<Expr>, contextOwner:Null<ClassType>):PluginRenderCall {
		final role = "`" + block + "` render function";
		final method = staticMethod(expression, role);
		final subject = role + " `" + method.display + "`";
		final pack = markupPackage();
		if (pack == null || !inMarkupPackage(method.className)) {
			final markup = pack ?? defaultMarkupPackage();
			PluginErrors.MarkupOutsidePackage.fail(subject + " is outside the markup package `" + markup + "`, whose markup escapes every value it prints",
				method.display, markup, expression.pos);
		}
		final path = owner.pack.concat([owner.name]).join(".");
		final arguments = method.arguments;
		final first = arguments[0];
		// The parameters as the function declares them, and the attributes parameter as a fix writes it.
		final taken = "(" + [
			for (argument in arguments)
				(argument.opt ? "?" : "") + argument.name + ":" + PluginError.typeText(argument.t)
		].join(", ") + ")";
		final attributesParameter = lowerFirst(owner.name) + ":" + owner.name;
		if (first == null || classPath(first.t) != path) {
			final leading = contextOwner == null ? attributesParameter : attributesParameter + ", context:" + contextOwner.name;
			PluginErrors.RenderParameters.fail(subject + " takes `" + PluginError.quote(taken) + "`, not the block's attributes class `" + owner.name
				+ "` first", method.display, leading,
				expression.pos);
		}
		if (first.opt) {
			PluginErrors.OptionalParameter.fail(subject + " parameter `" + first.name + "` is optional, but the block always passes its attributes",
				first.name, expression.pos);
		}
		if (!exactly(first.t, type -> classPath(type) == path)) {
			PluginErrors.NullableValue.fail(subject
				+ " parameter `"
				+ first.name
				+ "` has type `"
				+ PluginError.typeText(first.t)
				+ "`, which may be null, but the block always passes its attributes",
				PluginError.typeText(first.t), owner.name, expression.pos);
		}
		if (!isServerMarkup(method.result)) {
			final problem = subject
				+ " returns `"
				+ PluginError.typeText(method.result)
				+ "`, but WordPress prints what a render function returns as HTML as it is";
			PluginErrors.MarkupResultType.fail(problem, method.display, expression.pos);
		}
		// The parameters that the block passes before the loader's result and the settings, as a fix writes them.
		final leading = [first.name + ":" + owner.name];
		var index = 1;
		var contextName:Null<String> = null;
		if (contextOwner != null) {
			final contextPath = contextOwner.pack.concat([contextOwner.name]).join(".");
			final parameter = arguments[index];
			if (parameter == null || classPath(parameter.t) != contextPath) {
				final named = parameter == null || isObjectType(parameter.t) || isBlockContent(parameter.t) ? "context" : parameter.name;
				PluginErrors.RenderParameters.fail(subject + " takes `" + PluginError.quote(taken) + "`, but the block passes it `" + owner.name
					+ "` and then its context `" + contextOwner.name + "`",
					method.display, leading.concat([named + ":" + contextOwner.name]).join(", "), expression.pos);
			}
			requiredParameter(parameter, contextPath, contextOwner.name, role, "the block always passes its context", expression.pos);
			contextName = parameter.name;
			leading.push(parameter.name + ":" + contextOwner.name);
			index++;
		}
		if (contextOwner == null) {
			// A record class after the attributes that is not a listed settings class and holds one of WordPress's own
			// context values is a context class that the block does not name.
			final second = arguments[1];
			final secondPath = second == null ? null : classPath(second.t);
			final secondClass = second == null ? null : switch Context.follow(second.t) {
				case TInst(reference, _): reference.get();
				case _: null;
			};
			if (secondClass != null
				&& secondClass.meta.has(":structInit")
				&& !Lambda.exists(declaredPages, page -> page.className == secondPath)
				&& Lambda.exists(secondClass.fields.get(), field -> coreContextValue(field.name) != null)) {
				PluginErrors.ContextUndeclared.fail(subject + " takes `" + second.name + ":" + secondClass.name + "`, but the block declares no context class",
					secondClass.name,
					"Blocks.dynamicBlock", expression.pos);
			}
		}
		var contentName:Null<String> = null;
		final content = arguments[index];
		if (content != null && (isBlockContent(content.t) || isNullOf(content.t, isBlockContent))) {
			if (content.opt) {
				PluginErrors.OptionalParameter.fail(subject
					+ " parameter `"
					+ content.name
					+ "` is optional, but the block always passes its inner content, which is empty when it has none",
					content.name, expression.pos);
			}
			if (!exactly(content.t, isBlockContent)) {
				PluginErrors.NullableValue.fail(subject
					+ " parameter `"
					+ content.name
					+ "` has type `"
					+ PluginError.typeText(content.t)
					+ "`, which may be null, but the block always passes its inner content",
					PluginError.typeText(content.t), "BlockContent", expression.pos);
			}
			contentName = content.name;
			leading.push(content.name + ":BlockContent");
			index++;
		}
		for (later in arguments.slice(index)) {
			if (isBlockContent(later.t) || isNullOf(later.t, isBlockContent)) {
				PluginErrors.RenderParameters.fail(subject + " takes `" + PluginError.quote(taken) + "`, with the inner content `" + later.name
					+ "` after other values", method.display,
					leading.concat([later.name + ":BlockContent"]).join(", "), expression.pos);
			}
		}
		final passes = leading.length == 1 ? "the block's attributes" : "the block's attributes, "
			+ (contextName == null ? "" : "context")
			+ (contextName != null && contentName != null ? " and " : "")
			+ (contentName == null ? "" : "inner content");
		final next = arguments[index];
		if (loadExpr == null) {
			if (next != null && !isObjectType(next.t)) {
				PluginErrors.TooManyParameters.fail(subject
					+ " parameter `"
					+ next.name
					+ "` has type `"
					+ PluginError.typeText(next.t)
					+ "`, which is not a settings class, and the block has no `load` to pass it",
					"`"
					+ next.name
					+ "`", method.display, expression.pos);
			}
			return {
				className: method.className,
				methodName: method.methodName,
				attributesName: first.name,
				contextName: contextName,
				contentName: contentName,
				settings: settingsParameters(arguments.slice(index), role, method.display, passes, expression.pos),
				loader: null,
				location: method.location
			};
		}
		final loaded = loaderCall(loadExpr, owner, "`" + block + "` loader", null, contextOwner);
		if (next == null || isObjectType(next.t)) {
			// The author's own name for the loader's result where a later parameter has one.
			final named = Lambda.find(arguments.slice(index), argument -> !isObjectType(argument.t));
			final parameters = leading.concat([(named == null ? "data" : named.name) + ":" + loaded.shown]).join(", ");
			PluginErrors.RenderParameters.fail(subject + " takes `" + PluginError.quote(taken) + "`, but the block passes it `" + owner.name
				+ "` and then what `" + loaded.display + "` returns",
				method.display, parameters, expression.pos);
		}
		takesLoaded(next, loaded, subject, method.display, expression.pos);
		return {
			className: method.className,
			methodName: method.methodName,
			attributesName: first.name,
			contextName: contextName,
			contentName: contentName,
			settings: settingsParameters(arguments.slice(index + 1), role, method.display, passes + " and the loader's result", expression.pos),
			loader: loaded.loader(next.name),
			location: method.location
		};
	}

	/** Whether `type`, after typedefs, is `BlockContent`, the block's inner content. */
	static function isBlockContent(type:Type):Bool {
		return switch Context.follow(type) {
			case TAbstract(reference, []): reference.get().pack.join(".") == "wordpress.hx.hxx" && reference.get().name == "BlockContent";
			case _: false;
		};
	}

	/** Whether `type` is `Null<T>` of a `T` that `test` accepts, through typedefs. */
	static function isNullOf(type:Type, test:Type->Bool):Bool {
		return switch type {
			case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"): test(inner);
			case TMono(_) | TLazy(_) | TType(_, _):
				final next = Context.follow(type, true);
				next == type ? false : isNullOf(next, test);
			case _: false;
		};
	}

	/**
		Check that a markup function's parameter `parameter`, which `subject`
		names with its function, takes a loader's result: required, and of the
		type the loader returns, compared as the generated PHP rebuilds it
		(`loaderValue`), field by field.
	**/
	static function takesLoaded(parameter:{name:String, opt:Bool, t:Type}, loaded:LoadedCall, subject:String, callback:String, position:Position):Void {
		final role = subject + " parameter `" + parameter.name + "`";
		if (parameter.opt) {
			PluginErrors.OptionalParameter.fail(role + " is optional, but what `" + loaded.display + "` returns is always passed", parameter.name, position);
		}
		final actual = loaderValue(parameter.t, role, callback, null, position, true);
		if (RestRules.responseSignature(actual, false) != RestRules.responseSignature(loaded.result, false)) {
			PluginErrors.ParameterTypeDiffers.fail(role + " has type `" + PluginError.typeText(parameter.t) + "`, but `" + loaded.display + "` returns `"
				+ loaded.shown + "`", parameter.name,
				loaded.shown, position);
		}
	}

	/**
		A loader: a public static function of the private runtime, outside the
		markup and editor packages, that may read WordPress through
		`wordpresshx.api`. A block's loader may take its attributes record
		(`owner`) first, then its declared context. An intro's loader (`owner` null) takes the page's
		settings class (`pageClass`) or nothing; then a block's loader takes
		settings classes. It returns a record or an Array that markup can
		take (`loaderValue`, `PluginPlanRules.markupValue`). `loaderRole`
		names the loader in a report, such as "`acme/card` loader".
	**/
	static function loaderCall(expression:Expr, owner:Null<ClassType>, loaderRole:String, ?pageClass:String, ?contextOwner:ClassType):LoadedCall {
		final method = staticMethod(expression, loaderRole);
		final role = loaderRole + " `" + method.display + "`";
		if (inMarkupPackage(method.className)) {
			final pack = markupPackage() ?? defaultMarkupPackage();
			PluginErrors.CallbackInMarkupPackage.fail(role + " is in the markup package `" + pack + "`, which cannot read WordPress", method.display, pack,
				expression.pos);
		}
		final arguments = method.arguments;
		var attributesName:Null<String> = null;
		var rest = arguments;
		final ownerPath = owner == null ? null : owner.pack.concat([owner.name]).join(".");
		if (ownerPath != null && arguments.length > 0 && classPath(arguments[0].t) == ownerPath) {
			requiredParameter(arguments[0], ownerPath, owner.name, role, "the block always passes its attributes", expression.pos);
			attributesName = arguments[0].name;
			rest = arguments.slice(1);
		}
		var contextName:Null<String> = null;
		final contextPath = contextOwner == null ? null : contextOwner.pack.concat([contextOwner.name]).join(".");
		// A class already registered as settings kept that meaning in loaders before context was supported.
		final offersContext = contextPath != null && !Lambda.exists(declaredPages, page -> page.className == contextPath);
		if (attributesName != null && offersContext && rest.length > 0 && classPath(rest[0].t) == contextPath) {
			requiredParameter(rest[0], contextPath, contextOwner.name, role, "the block always passes its context", expression.pos);
			contextName = rest[0].name;
			rest = rest.slice(1);
		}
		final takes = owner == null ? "an intro's loader takes only the page's settings class `"
			+ simpleName(pageClass)
			+ "`" : "a block's loader takes only the attributes class `"
			+ owner.name
			+ "`"
			+ (!offersContext ? "" : ", its context `" + contextOwner.name + "` immediately after the attributes,")
			+ " and settings classes";
		for (index in 0...rest.length) {
			final argument = rest[index];
			final parameter = role + " parameter `" + argument.name + "`";
			final path = classPath(argument.t);
			final shown = "`" + PluginError.typeText(argument.t) + "`";
			if (!isObjectType(argument.t)
				|| (offersContext && path == contextPath)
				|| (owner == null && index > 0)
				|| (ownerPath != null && path == ownerPath && attributesName != null)) {
				PluginErrors.TooManyParameters.fail(parameter + " has type " + shown + ", but " + takes, "`" + argument.name + "`", method.display,
					expression.pos);
			}
			if (ownerPath != null && path == ownerPath) {
				PluginErrors.SettingsBeforeValue.fail(parameter
					+ " takes the attributes after the settings parameter `"
					+ rest[0].name + "`, but the block passes the attributes first",
					argument.name, rest[0].name, expression.pos);
			}
			if (owner == null && path != pageClass) {
				PluginErrors.ParameterTypeDiffers.fail(parameter + " has type " + shown + ", but the page passes its settings class `" + pageClass + "`",
					argument.name, simpleName(pageClass), expression.pos);
			}
		}
		final settings:Array<PluginSettingsParameter> = owner == null ? [
			for (argument in rest) {
				requiredParameter(argument, pageClass, simpleName(pageClass), role, "the page always passes its settings", expression.pos);
				{name: argument.name, className: pageClass};
			}
		] : settingsParameters(rest, loaderRole, method.display, "the block's attributes", expression.pos);
		final result = loaderResult(method, role, expression.pos);
		return {
			display: method.display,
			shown: PluginError.typeText(method.result),
			type: method.result,
			result: result,
			loader: parameter -> {
				className: method.className,
				methodName: method.methodName,
				attributesName: attributesName,
				contextName: contextName,
				settings: settings,
				result: result,
				parameter: parameter,
				location: method.location
			}
		};
	}

	/** What a loader returns, as markup can take it (`loaderValue`, `PluginPlanRules.markupValue`). `role` names the loader in a report. */
	static function loaderResult(method:StaticMethod, role:String, position:Position):PluginResponse {
		final example = "Array<{title:String}>";
		if (isVoid(method.result)) {
			PluginErrors.LoaderResultShape.fail(role + " returns `Void`, but markup takes what its loader returns", method.display, example, position);
		}
		final result = loaderValue(method.result, role, method.display, null, position, false);
		if (PluginPlanRules.markupValue(result) != null) {
			final returned = role + " returns `" + PluginError.quote(PluginError.typeText(method.result)) + "`";
			switch result {
				case ResponseRecord(fields) | ResponseList(ResponseRecord(fields)):
					final nested = Lambda.find(fields, field -> PluginPlanRules.markupValue(ResponseRecord([field])) != null) ?? fields[0];
					PluginErrors.NestedLoaderField.fail(returned + ", whose field `" + nested.name + "` holds a record or an `Array`", nested.name, position);
				case ResponseList(_):
					PluginErrors.LoaderResultShape.fail(returned + ", an `Array` whose items are neither records nor `String` values", method.display,
						example, position);
				case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseRenderedContent | ResponseUrl:
					PluginErrors.LoaderResultShape.fail(returned + ", one value rather than a record, an `Array` of records or an `Array<String>`",
						method.display, example, position);
			}
		}
		return result;
	}

	/**
		Refuse a parameter, which `role` names with its function, that is
		optional or nullable where `passer` always passes a `className`, whose
		short name is `shortName`.
	**/
	static function requiredParameter(argument:{name:String, opt:Bool, t:Type}, className:String, shortName:String, role:String, passer:String,
			position:Position):Void {
		final parameter = role + " parameter `" + argument.name + "`";
		if (argument.opt) {
			PluginErrors.OptionalParameter.fail(parameter + " is optional, but " + passer, argument.name, position);
		}
		if (!exactly(argument.t, type -> classPath(type) == className)) {
			PluginErrors.NullableValue.fail(parameter + " has type `" + PluginError.typeText(argument.t) + "`, which may be null, but " + passer,
				PluginError.typeText(argument.t), shortName, position);
		}
	}

	static function lowerFirst(value:String):String {
		return value.substr(0, 1).toLowerCase() + value.substr(1);
	}

	/**
		An edit view can opt into the same context record as the render
		function. Read only the keys listed in usesContext and narrow each
		foreign value with the same own-property guards as block comments.
	**/
	static function contextEdit(view:TypedExpr, written:Expr, context:{owner:ClassType, fields:Array<PluginContextField>}, block:String):Expr {
		final argument = switch Context.follow(view.t) {
			case TFun(arguments, _) if (arguments.length == 2): arguments[1];
			case _: return written;
		};
		final owner = context.owner;
		final position = written.pos;
		if (argument.opt || !exactly(argument.t, type -> switch type {
			case TInst(reference, []): reference.get().module == owner.module && reference.get().name == owner.name;
			case _: false;
		})) {
			PluginErrors.EditContextParameter.fail("The edit view of `" + block + "` must take its context `" + owner.name
				+ "` as a required second parameter when it reads context",
				owner.name, position);
		}
		if (owner.constructor == null || !owner.constructor.get().meta.has(":compilerGenerated")) {
			PluginErrors.EditContextConstructor.fail("Context class `" + owner.name + "` has a custom constructor", owner.name, owner.pos);
		}
		final values:Array<ObjectField> = [];
		for (field in context.fields) {
			final key = field.key ?? field.name;
			final read = switch field.value {
				case ContextString(text): macro @:pos(position) wordpress.hx.gutenberg.block._internal.CommentValues.string(source, $v{key}, $v{text});
				case ContextInt(number): macro @:pos(position) wordpress.hx.gutenberg.block._internal.CommentValues.int(source, $v{key}, $v{number});
				case ContextBool(flag): macro @:pos(position) wordpress.hx.gutenberg.block._internal.CommentValues.bool(source, $v{key}, $v{flag});
			};
			values.push({field: field.name, expr: read});
		}
		final record:Expr = {expr: EObjectDecl(values), pos: position};
		final edit = Context.storeTypedExpr(view);
		return macro @:pos(position) wordpress.hx.gutenberg.block._internal.DynamicBlockRuntime.withContext($edit, source -> $record);
	}

	/**
		The browser registration of one block: the Gutenberg builder's
		`DynamicBlock.register` or `StaticBlock.register` call with the block
		name and without `render`, typed here so that the views resolve through
		this module's imports and every error points at this declaration.

		What the server reads is replaced with the `block.json` fields that
		name it for WordPress: `context` with `usesContext`, the names of the
		context class's fields; `style` with the block's own `style.css`; and
		`viewScript` with the block's view entry and any shared runtime.
	**/
	static function editorRegistration(isDynamic:Bool, name:String, attributesOwner:ClassType, attributesExpr:Expr, nameExpr:Null<Expr>,
			fields:Map<String, Expr>, optionsExpr:Expr, context:Null<{
			owner:ClassType,
			fields:Array<PluginContextField>
		}>):Expr {
		final editor = editorPackage(optionsExpr.pos);
		var edit = fields.get("edit");
		for (view in (isDynamic ? ["edit"] : ["edit", "save"])) {
			final viewExpr = fields.get(view);
			final typedView = unwrap(Context.typeExpr(viewExpr));
			final role = "`" + name + "` " + view + " view";
			final member = switch typedView.expr {
				case TField(_, FStatic(reference, field)): {
						owner: reference.get(),
						path: reference.get().pack.concat([reference.get().name, field.get().name]).join(".")
					};
				case TFunction(_):
					PluginErrors.CallbackNotStaticMethod.fail(role + " is the anonymous function `" + PluginError.quote(ExprTools.toString(viewExpr))
						+ "`, which has no name that the editor script can register",
						viewExpr.pos);
				case _:
					PluginErrors.CallbackNotStaticMethod.fail(role + " `" + PluginError.quote(ExprTools.toString(viewExpr))
						+ "` is not the name of a static method", viewExpr.pos);
			};
			final owner = member.owner;
			final subject = role + " `" + member.path + "`";
			final stub = stubModule(owner);
			if (stub != null) {
				final pack = Lambda.find(stubbedPackages, candidate -> StringTools.startsWith(stub, candidate + ".")) ?? owner.pack.join(".");
				PluginErrors.EditorMemberOutsidePackage.fail(subject + " is in the markup package `" + pack + "`, whose code runs only on the server",
					member.path, editor, viewExpr.pos);
			}
			if (!StringTools.startsWith(owner.module, editor + ".")) {
				PluginErrors.EditorMemberOutsidePackage.fail(subject + " is outside the editor package `" + editor + "`, whose code runs in the browser",
					member.path, editor, viewExpr.pos);
			}
			if (view == "edit" && context != null) {
				edit = contextEdit(typedView, viewExpr, context, name);
			}
		}
		final options:Array<ObjectField> = [
			{field: "name", expr: nameExpr == null ? macro @:pos(attributesExpr.pos) $v{name} : nameExpr}
		];
		final written = switch optionsExpr.expr {
			case EObjectDecl(entries): entries;
			case _: [];
		};
		for (entry in written) {
			switch entry.field {
				case "name" | "render" | "load":
				case "edit":
					options.push({field: "edit", expr: edit});
				case "context":
					final names:Array<Expr> = [
						for (field in context.fields)
							macro @:pos(entry.expr.pos) $v{field.key ?? field.name}
					];
					options.push({field: "usesContext", expr: {expr: EArrayDecl(names), pos: entry.expr.pos}});
				case "providesContext" if (!entry.expr.expr.match(EArrayDecl(_))):
					final provided = blockContextClass(entry.expr, name, attributesOwner, "providesContext");
					final mappings = [
						for (field in contextFields(provided, attributesOwner))
							macro @:pos(entry.expr.pos) {name: $v{field.key}, attribute: $v{field.name}}
					];
					options.push({field: "providesContext", expr: {expr: EArrayDecl(mappings), pos: entry.expr.pos}});
				case "style":
					options.push({field: "style", expr: macro @:pos(entry.expr.pos) $v{"file:./" + BLOCK_STYLE}});
				case "viewScript":
					final slug = name.substr(name.indexOf("/") + 1);
					final refs = if (Context.defined(SPLIT_VIEWS)) {
						macro @:pos(entry.expr.pos) ["file:../../view/shared.js", $v{"file:../../view/block-" + slug + ".js"}];
					} else {
						macro @:pos(entry.expr.pos) "file:../../view/view.js";
					}
					options.push({field: "viewScript", expr: refs});
				case "deprecations":
					options.push({field: entry.field, expr: deprecationsForBuilder(entry.expr)});
				case _:
					options.push({field: entry.field, expr: entry.expr});
			}
		}
		if (!isDynamic) {
			refuseTranslatedSaves(name, fields.get("save"), fields.get("deprecations"));
		}
		if (isDisplayRequest()) {
			// A deprecation without options yet, which the builder does not get (`deprecationsForBuilder`): its attributes class
			// as written, where the editor's cursor may be.
			for (deprecation in deprecationCalls(optionsExpr)) {
				if (deprecation.arguments.length == 1) {
					Context.typeExpr(deprecation.arguments[0]);
				}
			}
		}
		final builderOptions:Expr = {expr: EObjectDecl(options), pos: optionsExpr.pos};
		final call = isDynamic ? macro @:pos(optionsExpr.pos) wordpress.hx.gutenberg.block.DynamicBlock.register($attributesExpr,
			$builderOptions) : macro @:pos(optionsExpr.pos) wordpress.hx.gutenberg.block.StaticBlock.register($attributesExpr, $builderOptions);
		final typed = Context.typeExpr(call);
		final captured = outerLocal(typed);
		if (captured != null) {
			PluginErrors.BlockReadsLocal.fail("Block `"
				+ name
				+ "` reads the local variable `"
				+ captured.name
				+ "` of the code around `WordPress.plugin`, which the browser script that registers the block does not have",
				captured.name, captured.position);
		}
		return Context.storeTypedExpr(typed);
		}

	/**
		The first local variable that a typed registration reads but does not
		declare itself, or null. The registration is replayed in the editor
		entry's `main`, where locals of the entry point's code do not exist.
	**/
	static function outerLocal(expression:TypedExpr):Null<{name:String, position:Position}> {
		final declared = new Map<Int, Bool>();
		function declare(node:TypedExpr):Void {
			switch node.expr {
				case TVar(variable, _):
					declared.set(variable.id, true);
				case TFunction(method):
					for (argument in method.args) {
						declared.set(argument.v.id, true);
					}
				case TFor(variable, _, _):
					declared.set(variable.id, true);
				case TTry(_, catches):
					for (handler in catches) {
						declared.set(handler.v.id, true);
					}
				case _:
			}
			TypedExprTools.iter(node, declare);
		}
		declare(expression);
		var found:Null<{name:String, position:Position}> = null;
		function find(node:TypedExpr):Void {
			if (found != null) {
				return;
			}
			switch node.expr {
				case TLocal(variable) if (!declared.exists(variable.id)):
					found = {name: variable.name, position: node.pos};
				case _:
					TypedExprTools.iter(node, find);
			}
		}
		find(expression);
		return found;
	}

	/**
		The `editor` entries of `WordPress.plugin`, in order. Both compiles
		read them: the server compile records each in the plan, and the editor
		compile also types its registration for the editor script.
	**/
	static function collectEditor(expression:Expr):Array<Collected<PluginEditorExtension>> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _:
				final written = PluginError.quote(ExprTools.toString(expression));
				PluginErrors.ListNotArrayLiteral.fail("`editor` is `" + written + "`, not an array literal", "editor", "editor: [" + EDITOR_EXAMPLE + "]",
					expression.pos);
		};
		final collected:Array<Collected<PluginEditorExtension>> = [];
		for (entry in entries) {
			// One report for both refusals: an entry that is not such a call, and one that types without collecting exactly one.
			final before = collected.length;
			if (isEditorCall(entry)) {
				editorCollection = collected;
				final typed = Context.typeExpr(entry);
				editorCollection = null;
				// In a display request, an entry that is still being typed types as written and collects nothing (`collectEditorEntry`).
				if (isDisplayRequest() || collected.length == before + 1 && isEditorMarker(typed)) {
					continue;
				}
			}
			PluginErrors.ListEntryNotDeclaration.fail("`editor` entry `"
				+ PluginError.quote(ExprTools.toString(entry))
				+ "` is not an `Editor.sidebar`, `Editor.metaPanel`, `Editor.store` or `Editor.onLoad` call",
				EDITOR_EXAMPLE, entry.pos);
		}
		return collected;
	}

	/** An editor entry to show in a fix. */
	static inline final EDITOR_EXAMPLE = "Editor.sidebar(Readiness.render, {title: \"Readiness\"})";

	static function isEditorCall(expression:Expr):Bool {
		return switch expression.expr {
			case EParenthesis(inner): isEditorCall(inner);
			case ECall({expr: EField(_, "sidebar" | "store" | "onLoad" | "metaPanel")}, _): true;
			case _: false;
		};
	}

	static function isEditorMarker(expression:TypedExpr):Bool {
		return switch expression.expr {
			case TParenthesis(inner): isEditorMarker(inner);
			case TField(_, FStatic(owner, field)): isApiType(owner.get()
					.module, owner.get().name, "EditorRegistration") && field.get().name == "collected";
			case _: false;
		};
	}

	/**
		One `Editor.sidebar`, `Editor.store` or `Editor.onLoad` call
		(`Editor.metaPanel` is `collectMetaPanel`). Both
		compiles check the member it names and the sidebar's options and
		record the entry; the editor compile also types its registration in
		the editor script, where a wrong type is an error at the member.
	**/
	public static function collectEditorEntry(kind:PluginEditorKind, target:Null<Expr>, optionsExpr:Null<Expr>):Expr {
		final marker = macro wordpresshx.WordPress.EditorRegistration.collected;
		if (isDisplayRequest() && !isEditorCompile()) {
			// An editor entry is browser code, which only the editor compile types.
			return marker;
		}
		if (isDisplayRequest() && (isOmitted(target) || kind == Sidebar && isOmitted(optionsExpr))) {
			// An entry that is still being typed: its checks would refuse it before reaching the cursor, so only what it has is typed.
			return displayed([target], marker);
		}
		final label = "Editor." + kind;
		final entries = editorCollection;
		if (entries == null) {
			PluginErrors.DeclarationOutsideList.fail("`" + label + "` is called outside the `editor` of `WordPress.plugin`, so it adds nothing to the editor",
				label, "editor", Context.currentPos());
		}
		refuseEmptyCall(label, [target, optionsExpr], switch kind {
			case Sidebar: EDITOR_EXAMPLE;
			case Store: "Editor.store(TodoStore.store)";
			case OnLoad: "Editor.onLoad(TodoStore.watch)";
			case MetaPanel: META_PANEL_EXAMPLE;
		});
		final member = editorMember(target, label, kind);
		var name = member.path;
		var namePosition = target.pos;
		var registration:Null<Expr> = null;
		switch kind {
			case Sidebar:
				if (isOmitted(optionsExpr)) {
					PluginErrors.OptionsLeftOut.fail("`"
						+ label
						+ "` is called without options",
						label
						+ "("
						+ PluginError.quote(ExprTools.toString(target))
						+ ", {title: \""
						+ member.className
						+ "\"})", Context.currentPos());
				}
				final sidebar = sidebarOptions(optionsExpr, label, member.className);
				final slug = requiredDefine("wordpress-hx-project-id", target.pos);
				final nameExpr = sidebar.name;
				if (nameExpr != null) {
					name = switch nameExpr.expr {
						case EConst(CString(text, _)): text;
						case _:
							PluginErrors.NotStringLiteral.fail("`"
								+ label
								+ "` `name` is `"
								+ PluginError.quote(ExprTools.toString(nameExpr))
								+ "`, not a string literal",
								"name: \""
								+ PluginPlanRules.suggestedEditorPluginName(slug, member.className)
								+ "\"", nameExpr.pos);
					};
					namePosition = nameExpr.pos;
					if (!PluginPlanRules.validEditorPluginName(name)) {
						PluginErrors.InvalidSidebarName.fail("`" + label + "` name `" + PluginError.quote(name) + "` " + sidebarNameRule(name),
							PluginPlanRules.suggestedEditorPluginName(slug, member.className), nameExpr.pos);
					}
				} else {
					name = PluginPlanRules.editorPluginName(slug, member.className);
					if (!PluginPlanRules.validEditorPluginName(name)) {
						PluginErrors.InvalidSidebarName.fail("`" + label + "` would name the sidebar `" + PluginError.quote(name)
							+ "` from the plugin slug `" + slug + "` and the class `" + member.className + "`, and that name " + sidebarNameRule(name),
							PluginPlanRules.suggestedEditorPluginName(slug, member.className), target.pos);
					}
				}
				final sidebarNames = [
					for (existing in entries)
						if (existing.value.kind == Sidebar) existing.value.name
				];
				final panelClass = metaPanelPluginNames.get(name);
				if (panelClass != null) {
					PluginErrors.EditorPluginNameTaken.fail("The sidebar `" + name + "` has the editor plugin name of the meta panel of `" + panelClass + "`",
						name + "-sidebar", namePosition);
				}
				if (sidebarNames.indexOf(name) >= 0) {
					var number = 2;
					while (sidebarNames.indexOf(name + "-" + number) >= 0) {
						number++;
					}
					PluginErrors.SidebarNameTwice.fail("Two sidebars are named `" + name + "`, and WordPress registers one editor plugin per name",
						name + "-" + number, namePosition);
				}
				if (isEditorCompile()) {
					final postTypes:Array<Expr> = [
						for (postType in sidebar.postTypes)
							macro @:pos(postType.position) wordpress.hx.gutenberg.editor.PostTypeName.literal($v{postType.name})
					];
					final title = sidebar.title;
					registration = macro @:pos(optionsExpr.pos) wordpress.hx.gutenberg.editor.EditorSidebar.register(@:pos(namePosition)
						wordpress.hx.gutenberg.editor.PluginName.literal($v{name}), @:pos(title.position) wordpress.hx.gutenberg.i18n.I18n.__($v{title.text},
							$v{slug}),
						[$a{postTypes}], $target);
				}
			case Store:
				for (existing in entries) {
					if (existing.value.kind == Store && existing.value.name == name) {
						PluginErrors.EditorEntryTwice.fail("`"
							+ label
							+ "` names `"
							+ name
							+ "` twice, and WordPress's data registry registers a store once",
							label
							+ "("
							+ PluginError.quote(ExprTools.toString(target))
							+ ")", target.pos);
					}
				}
				if (isEditorCompile()) {
					registration = macro @:pos(target.pos) wordpress.hx.gutenberg.data.DataStores.register($target);
				}
			case OnLoad:
				for (existing in entries) {
					if (existing.value.kind == OnLoad && existing.value.name == name) {
						PluginErrors.EditorEntryTwice.fail("`"
							+ label
							+ "` names `"
							+ name
							+ "` twice, so the editor script would call it twice",
							label
							+ "("
							+ PluginError.quote(ExprTools.toString(target))
							+ ")", target.pos);
					}
				}
				if (isEditorCompile()) {
					registration = macro @:pos(target.pos) ($target : () -> Void)();
				}
			case MetaPanel:
				// `Editor.metaPanel` names a post type class, not a member: `collectMetaPanel`.
				throw new haxe.Exception("Editor.metaPanel is collected by collectMetaPanel");
		}
		if (registration != null) {
			editorEntries.push(Context.storeTypedExpr(Context.typeExpr(registration)));
			editorPlan.push(kind + " " + name);
		}
		entries.push({
			value: {
				kind: kind,
				name: name,
				location: sourceLocation(target.pos)
			},
			position: namePosition
		});
		return macro wordpresshx.WordPress.EditorRegistration.collected;
	}

	/** A meta panel to show in a fix. */
	static inline final META_PANEL_EXAMPLE = "Editor.metaPanel(Task)";

	/** The options of `Editor.metaPanel`. */
	static final META_PANEL_OPTIONS = ["title", "controls"];

	/**
		One `Editor.metaPanel` call. Both compiles check the post type class
		and the options, among them `controls` against the class's fields,
		and record the entry under the post type's name; the server compile
		also checks that the class is a post type of `postTypes` with meta and
		with the block editor, and the editor compile types the panel's
		registration from the class's fields (`postMetaFields`), as the server
		compile reads them, and the post type's name as `PostTypes.of` writes
		it (`editorPostTypeName`), and each control against its field's type.
	**/
	public static function collectMetaPanel(postTypeExpr:Null<Expr>, optionsExpr:Null<Expr>):Expr {
		final marker = macro wordpresshx.WordPress.EditorRegistration.collected;
		final label = "Editor.metaPanel";
		if (isDisplayRequest()) {
			// The class, the title and each control as written; the checks would refuse an entry that is still being typed.
			return displayed([postTypeExpr].concat(optionValues(optionsExpr, ["title"])).concat(displayedControls(optionsExpr)), marker);
		}
		final entries = editorCollection;
		if (entries == null) {
			PluginErrors.DeclarationOutsideList.fail("`" + label + "` is called outside the `editor` of `WordPress.plugin`, so it adds nothing to the editor",
				label, "editor", Context.currentPos());
		}
		refuseEmptyCall(label, [postTypeExpr, optionsExpr], META_PANEL_EXAMPLE);
		final written = PluginError.quote(ExprTools.toString(postTypeExpr));
		final slug = requiredDefine("wordpress-hx-project-id", postTypeExpr.pos);
		final options = metaPanelOptions(optionsExpr, label);
		// The server compile checks the reference first, so that `Post` or `Page`, which are no classes, get their own error.
		final name = isEditorCompile() ? editorPostTypeName(postTypeExpr) : metaPanelPostType(postTypeExpr, label, written);
		final owner = typedClass(postTypeExpr);
		if (name == null || owner == null) {
			PluginErrors.PostTypeReferenceForm.fail("`" + label + "` post type `" + written + "` is not a post type class of the plugin",
				"a post type class of the plugin", postTypeExpr.pos);
		}
		final className = owner.pack.concat([owner.name]).join(".");
		for (existing in entries) {
			if (existing.value.kind == MetaPanel && existing.value.name == name) {
				PluginErrors.MetaPanelTwice.fail("`"
					+ label
					+ "` names the post type `"
					+ name
					+ "` twice, and its editor shows one panel for it",
					label
					+ "("
					+ written
					+ ")", postTypeExpr.pos);
			}
		}
		final pluginName = PluginPlanRules.metaPanelPluginName(slug, owner.name);
		for (existing in entries) {
			if (existing.value.kind == Sidebar && existing.value.name == pluginName) {
				PluginErrors.EditorPluginNameTaken.fail("The sidebar `" + pluginName + "` has the editor plugin name of the meta panel of `" + className
					+ "`", pluginName + "-sidebar",
					existing.position);
			}
		}
		final fields = [for (field in postMetaFields(owner, className, slug)) field.value];
		final controls = options.controls == null ? new Map<String, MetaPanelChoice>() : metaPanelControls(options.controls, fields, owner.name,
			label + "(" + written + ")");
		if (isEditorCompile()) {
			final title = options.title ?? defaultPanelTitle(postTypeExpr, owner);
			final registration = Lambda.count(controls) == 0 ? metaPanelRegistration(pluginName, name, title, fields, owner, slug,
				postTypeExpr.pos) : controlledPanelRegistration(pluginName, name, title, fields, controls, owner, slug, postTypeExpr.pos);
			editorEntries.push(Context.storeTypedExpr(Context.typeExpr(registration)));
			editorPlan.push(MetaPanel + " " + name);
		}
		metaPanelPluginNames.set(pluginName, className);
		entries.push({
			value: {
				kind: MetaPanel,
				name: name,
				location: sourceLocation(postTypeExpr.pos)
			},
			position: postTypeExpr.pos
		});
		return marker;
	}

	/**
		In the server compile, the post type of `Editor.metaPanel`: a post type
		class of `postTypes`, named as the editor compile reads it, whose class
		has fields and whose posts open in the block editor.
	**/
	static function metaPanelPostType(expression:Expr, label:String, written:String):String {
		// A name in quotes: the panel's fields are the class's, so it takes the class.
		switch unwrapped(expression).expr {
			case EConst(CString(value, _)):
				final named = Lambda.find(declaredPostTypes, postType -> postType.name == value);
				PluginErrors.PostTypeReferenceForm.fail("`"
					+ label
					+ "` post type `"
					+ written
					+ "` names a post type by string; a meta panel takes a post type class of the plugin",
					named == null ? "a post type class of the plugin" : "`"
					+ simpleName(named.className)
					+ "`", expression.pos);
			case _:
		}
		// A class that is no post type of the plugin: the fix names one, not `Post` or `Page`, which a panel does not take.
		final owner = typedClass(expression);
		if (owner != null) {
			final className = owner.pack.concat([owner.name]).join(".");
			if (!Lambda.exists(declaredPostTypes, postType -> postType.className == className)) {
				final choice = declaredPostTypes.length == 0 ? "a post type class of `postTypes`" : "a post type class of `postTypes`, such as `"
					+ simpleName(declaredPostTypes[0].className)
					+ "`";
				PluginErrors.UnknownPostTypeReference.fail("`"
					+ label
					+ "` post type `"
					+ written
					+ "` names the class `"
					+ className
					+ "`, which `postTypes` of `WordPress.plugin` does not declare as a post type",
					owner.name, choice, expression.pos);
			}
		}
		final name = sidebarPostTypeReference(expression, label, "post type");
		final declared = Lambda.find(declaredPostTypes, postType -> postType.name == name);
		if (declared == null) {
			final example = Lambda.find(declaredPostTypes, postType -> postType.meta.length > 0);
			PluginErrors.MetaPanelCorePostType.fail("`" + label + "` names core's post type `" + name + "`, whose meta the plugin does not declare",
				example == null ? "a post type class of the plugin, with fields, declared in `postTypes`" : "a post type class of the plugin, such as `" +
				simpleName(example.className) + "`",
				expression.pos);
		}
		refuseEditorOfHidden(name, label, "panels", "this `Editor.metaPanel` entry", expression.pos);
		final className = simpleName(declared.className);
		if (declared.meta.length == 0) {
			PluginErrors.MetaPanelWithoutMeta.fail("`" + label + "` names the post type `" + name + "`, whose class `" + className
				+ "` has no fields, so it has no meta to edit", className,
				expression.pos);
		}
		if (declared.supports.indexOf(SupportsEditor) < 0) {
			PluginErrors.MetaPanelWithoutEditor.fail("`"
				+ label
				+ "` names the post type `"
				+ name
				+ "`, whose `supports` leaves out `Editor`, so WordPress opens its posts in the classic editor, which shows no panels",
				className, expression.pos);
		}
		return name;
	}

	/** Refuses a sidebar or a meta panel for a post type of the plugin whose posts open in the classic editor. The editor compile knows no declaration. */
	static function refuseEditorOfHidden(name:String, label:String, missing:String, entry:String, position:Position):Void {
		final declared = Lambda.find(declaredPostTypes, postType -> postType.name == name);
		if (declared != null && declared.hiddenFromVisitors) {
			PluginErrors.EditorOfHiddenPostType.fail("`"
				+ label
				+ "` names the post type `"
				+ name
				+ "`, which is `hiddenFromVisitors`, so WordPress opens its posts in the classic editor, which shows no "
				+ missing,
				entry, position);
		}
	}

	/** The class that `expression` names, or null for any other expression, such as `Post`, which types only as a `CorePostType`. */
	static function typedClass(expression:Expr):Null<ClassType> {
		final typed = try {
			Context.typeExpr(expression);
		} catch (_:haxe.macro.Expr.Error) {
			null;
		};
		return switch typed == null ? null : unwrap(typed).expr {
			case TTypeExpr(TClassDecl(reference)): reference.get();
			case _: null;
		};
	}

	/** Resolve only the class names and import aliases that could supply this panel's label. */
	static function defaultPanelTitle(expression:Expr, owner:ClassType):PanelTitle {
		final names = [owner.name];
		for (item in Context.getLocalImports()) {
			switch item.mode {
				case IAsName(alias) if (item.path[item.path.length - 1].name == owner.name):
					names.push(alias);
				case _:
			}
		}
		for (label in editorPostTypeLabels) {
			if (names.indexOf(writtenClassName(label.reference)) < 0) {
				continue;
			}
			final type = typedClass(label.reference);
			if (type != null && type.module == owner.module && type.name == owner.name) {
				return label.title;
			}
		}
		return {text: PluginPlanRules.postTypeSingular(owner.name), position: expression.pos};
	}

	/**
		`Editor.metaPanel`'s options: the `title`, with the rules of a
		sidebar's title, and `controls`, as written (`metaPanelControls` reads
		it against the class's fields).
	**/
	static function metaPanelOptions(expression:Null<Expr>, label:String):{title:Null<PanelTitle>, controls:Null<Expr>} {
		if (isOmitted(expression)) {
			return {title: null, controls: null};
		}
		final titleExample = "title: \"Task details\"";
		final entries = switch expression.expr {
			case EObjectDecl(entries): entries;
			// Haxe reads `{}` as an empty block: options without a title.
			case EBlock([]): [];
			case _:
				PluginErrors.OptionsNotObject.fail("`" + label + "` options are `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not an object literal",
					"{" + titleExample + "}", expression.pos);
		};
		var title:Null<PanelTitle> = null;
		var controls:Null<Expr> = null;
		final unset = [
			for (option in META_PANEL_OPTIONS)
				if (!Lambda.exists(entries, entry -> entry.field == option)) option
		];
		for (entry in entries) {
			if (entry.field == "postTypes") {
				PluginErrors.MetaPanelOtherOption.fail("`" + label + "` sets `postTypes`, which only a sidebar takes", "postTypes",
					"a meta panel shows only in its own post type's editor", entry.expr.pos);
			}
			// Only suggest an unset option close to the name the author wrote.
			if (META_PANEL_OPTIONS.indexOf(entry.field) < 0 && (unset.length == 0 || PluginError.misspelled(entry.field, unset) == null)) {
				PluginErrors.MetaPanelOtherOption.fail("`" + label + "` has no option `" + entry.field + "`", entry.field,
					"a meta panel's options are `title` and `controls`", entry.expr.pos);
			}
			if (META_PANEL_OPTIONS.indexOf(entry.field) < 0) {
				PluginErrors.UnknownOption.fail("`" + label + "` has no option `" + entry.field + "`", entry.field,
					PluginError.optionChoice(entry.field, unset, label), entry.expr.pos);
			}
			if (entry.field == "controls") {
				if (controls != null) {
					PluginErrors.OptionTwice.fail("`" + label + "` sets `controls` twice", "controls", entry.expr.pos);
				}
				controls = entry.expr;
				continue;
			}
			if (title != null) {
				PluginErrors.OptionTwice.fail("`" + label + "` sets `title` twice", "title", entry.expr.pos);
			}
			final text = switch entry.expr.expr {
				case EConst(CString(text, _)): text;
				case _:
					PluginErrors.NotStringLiteral.fail("`"
						+ label
						+ "` `title` is `"
						+ PluginError.quote(ExprTools.toString(entry.expr))
						+ "`, not a string literal, so the editor script cannot translate it",
						titleExample, entry.expr.pos);
			};
			if (!PluginPlanRules.validSidebarTitle(text)) {
				PluginErrors.InvalidSidebarTitle.fail("`" + label + "` title `" + PluginError.quote(text) + "` " + sidebarTitleRule(text),
					suggestedSidebarTitle(text, "Task details"), entry.expr.pos);
			}
			title = {text: text, position: entry.expr.pos};
		}
		return {title: title, controls: controls};
	}

	/**
		`Editor.metaPanel`'s `controls`: an object literal that maps fields of
		the post type class `className`, each once, to `Hidden` or to a
		public static member of the editor package (`editorMember`), and
		that leaves at least one field with a control. `entry` is the call,
		for a fix. Only the editor compile types the editor package, so it
		checks each member against its field's type (`checkMetaControl`).
	**/
	static function metaPanelControls(expression:Expr, fields:Array<PluginPostMeta>, className:String, entry:String):Map<String, MetaPanelChoice> {
		final label = "Editor.metaPanel";
		final names = [for (field in fields) field.field];
		final entries = switch expression.expr {
			case EObjectDecl(entries): entries;
			// Haxe reads `{}` as an empty block: no field has a control of its own.
			case EBlock([]): [];
			case _:
				// Hiding the only field would leave the panel empty, so the example of a class with one field is a control.
				final example = switch names {
					case []: "controls: {}";
					case [only]: "controls: {" + only + ": " + className + "Controls." + only + "}";
					case _: "controls: {" + names[0] + ": Hidden}";
				};
				PluginErrors.ControlsNotObject.fail("`" + label + "` `controls` is `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not an object literal", example,
					expression.pos);
		};
		final choices = new Map<String, MetaPanelChoice>();
		for (field in entries) {
			if (names.indexOf(field.field) < 0) {
				PluginErrors.UnknownMetaField.fail("`" + label + "` `controls` names `" + field.field + "`, which is not a field of `" + className + "`",
					field.field, PluginError.nameChoice(field.field, names), field.expr.pos);
			}
			if (choices.exists(field.field)) {
				PluginErrors.OptionTwice.fail("`" + label + "` `controls` sets `" + field.field + "` twice", field.field, field.expr.pos);
			}
			choices.set(field.field,
				isHiddenControl(field.expr) ? HiddenField : OwnControl(field.expr, editorMember(field.expr, label, MetaPanel, "`" + label + "` control")));
		}
		final shown = Lambda.exists(fields, field -> switch choices.get(field.field) {
			case HiddenField: false;
			case null | OwnControl(_, _): true;
		});
		if (!shown) {
			PluginErrors.MetaPanelAllHidden.fail("`" + label + "` `controls` hides every field of `" + className + "`, so the panel would show nothing",
				entry, expression.pos);
		}
		return choices;
	}

	/** Whether `expression` is the `PanelControl` constant `Hidden`, written in place as `Hidden` or `PanelControl.Hidden`. */
	static function isHiddenControl(expression:Expr):Bool {
		final named = switch unwrapped(expression).expr {
			case EConst(CIdent("Hidden")) | EField(_, "Hidden"): true;
			case _: false;
		};
		if (!named) {
			return false;
		}
		final typed = try {
			Context.typeExpr(macro @:pos(expression.pos) ($expression : wordpresshx.WordPress.PanelControl));
		} catch (_:haxe.macro.Expr.Error) {
			null;
		};
		return typed != null && constantString(typed) == "hidden";
	}

	/**
		`Editor.metaPanel`'s controls in a display request: `Hidden` typed as
		the `PanelControl` it is in a build, and, in the editor compile, each
		control as written, so that an editor hovers and completes them. The
		server compiles see the editor package as stand-ins, which type no
		control.
	**/
	static function displayedControls(options:Null<Expr>):Array<Null<Expr>> {
		final values:Array<Null<Expr>> = [];
		for (controls in optionValues(options, ["controls"])) {
			switch controls.expr {
				case EObjectDecl(fields) | EDisplay({expr: EObjectDecl(fields)}, _):
					for (field in fields) {
						final value = field.expr;
						// The value at the cursor is wrapped in `EDisplay`.
						switch value.expr {
							case EConst(CIdent("Hidden")) | EDisplay({expr: EConst(CIdent("Hidden"))}, _):
								values.push(macro @:pos(value.pos) ($value : wordpresshx.WordPress.PanelControl));
							case _ if (isEditorCompile()):
								values.push(value);
							case _:
						}
					}
				case _ if (isEditorCompile()):
					values.push(controls);
				case _:
			}
		}
		return values;
	}

	/**
		In the editor compile, refuse a control of the field `field` of
		the class `owner` that is not a component taking the field's
		`MetaControl<T>` and returning a node: `checkMetaControl` names what
		it takes or returns instead.
	**/
	static function checkMetaControl(target:Expr, path:String, field:PluginPostMeta, owner:ClassType):Void {
		final set = ClosedSet.ofField(owner, field.field);
		final valueType = set == null ? metaValueType(field.kind) : ClosedSet.complexType(set);
		final typeName = set != null ? set.get().name : switch field.kind {
			case StringMeta(_) | ChoiceMeta(_, _): "String";
			case IntMeta(_): "Int";
			case BoolMeta(_): "Bool";
		};
		final control = Context.resolveType(macro :wordpress.hx.gutenberg.editor.MetaControl<$valueType>, target.pos);
		final expected = Context.resolveType(macro :wordpress.hx.gutenberg.editor.MetaControl<$valueType>->wordpress.hx.gutenberg.react.ReactTypes.ReactNode,
			target.pos);
		final actual = Context.typeof(target);
		if (Context.unify(actual, expected)) {
			return;
		}
		final found = switch Context.follow(actual) {
			case TFun([], _): "takes no argument";
			case TFun([argument], _) if (!Context.unify(control, argument.t)): "takes `" + shownType(argument.t) + "`";
			case TFun([_], result): "returns `" + shownType(result) + "`";
			case TFun(arguments, _): "takes " + arguments.length + " arguments";
			case other: "is `" + shownType(other) + "`, not a function";
		};
		PluginErrors.MetaControlType.fail("`Editor.metaPanel` control `" + path + "` of the `" + typeName + "` field `" + owner.name + "." + field.field
			+ "` " + found, path, typeName,
			target.pos);
	}

	/** `type` for a report: `MetaControl<String>` for that typedef, else as Haxe prints it. */
	static function shownType(type:Type):String {
		return switch type {
			case TType(reference, [parameter]) if (reference.get().name == "MetaControl"): "MetaControl<" + shownType(parameter) + ">";
			case _: PluginError.quote(TypeTools.toString(type));
		};
	}

	/** The Haxe type of a post meta value in the editor's meta record, which holds the word of a closed set. */
	static function metaValueType(kind:PluginMetaKind):ComplexType {
		return switch kind {
			case StringMeta(_) | ChoiceMeta(_, _): macro :String;
			case IntMeta(_): macro :Int;
			case BoolMeta(_): macro :Bool;
		};
	}

	static function metaFallbackHelp(slug:String):Expr {
		return macro wordpress.hx.gutenberg.i18n.I18n.__("WordPress could not read the saved value. This field shows its default.", $v{slug});
	}

	/**
		The editor compile's registration of a meta panel without `controls`:
		`PostMetaPanel.register` with the panel's editor plugin name, the post
		type, the translated title, the reader of the plugin's own key of the
		editor settings (`metaSettingsReader`), and one field per meta value
		(`metaFieldExpr`), each typed against a record of the post type's meta
		(`metaRecordType`).
	**/
	static function metaPanelRegistration(pluginName:String, postType:String, title:PanelTitle, fields:Array<PluginPostMeta>, owner:ClassType, slug:String,
			position:Position):Expr {
		final metaType = metaRecordType(fields, position);
		final controls:Array<Expr> = [
			for (field in fields)
				metaFieldExpr(field, owner, metaType, slug, position, true)
		];
		return macro @:pos(position) wordpress.hx.gutenberg.editor.PostMetaPanel.register(wordpress.hx.gutenberg.editor.PluginName.literal($v{pluginName}),
			wordpress.hx.gutenberg.editor.PostTypeName.literal($v{postType}), @:pos(title.position) wordpress.hx.gutenberg.i18n.I18n.__($v{title.text},
				$v{slug}),
			${metaSettingsReader(slug, position)}, ([$a{controls}] : Array<wordpress.hx.gutenberg.editor.PostMetaField<$metaType>>), ${metaFallbackHelp(slug)});
	}

	/**
		The editor compile's registration of a meta panel with `controls`:
		`PostMetaPanel.registerWithControls`, with the same arguments as
		`metaPanelRegistration` but one `PostMetaControl` per field, in the
		class's order: `Generated` for a field that `controls` leaves out,
		`Omitted` for a hidden one, and `OwnText`, `OwnInt` or `OwnBool` with
		the component for a field with one, which `checkMetaControl` checks
		first. A control of a closed set takes its constants, not their words
		(`MetaChoice`). A hidden field shows no label, so its label is not
		translated.
	**/
	static function controlledPanelRegistration(pluginName:String, postType:String, title:PanelTitle, fields:Array<PluginPostMeta>,
			controls:Map<String, MetaPanelChoice>, owner:ClassType, slug:String, position:Position):Expr {
		final metaType = metaRecordType(fields, position);
		final entries:Array<Expr> = [
			for (field in fields) {
				switch controls.get(field.field) {
					case null:
						macro wordpress.hx.gutenberg.editor.PostMetaControl.Generated(${metaFieldExpr(field, owner, metaType, slug, position, true)});
					case HiddenField:
						macro wordpress.hx.gutenberg.editor.PostMetaControl.Omitted(${metaFieldExpr(field, owner, metaType, slug, position, false)});
					case OwnControl(target, member):
						checkMetaControl(target, member.path, field, owner);
						final read = metaFieldReader(field, metaType, position);
						final write = metaFieldWriter(field, metaType, position);
						final label = metaFieldLabel(field, slug, true);
						switch field.kind {
							case StringMeta(text):
								macro wordpress.hx.gutenberg.editor.PostMetaControl.OwnText($v{field.key}, $label, $v{text}, $read, $write, $target);
							case ChoiceMeta(word, _):
								final set = ClosedSet.ofField(owner, field.field);
								final view = macro wordpress.hx.gutenberg.editor.MetaChoice.control(${ClosedSet.all(set, position)},
									${ClosedSet.constant(set, word, position)}, $target);
								macro wordpress.hx.gutenberg.editor.PostMetaControl.OwnText($v{field.key}, $label, $v{word}, $read, $write, $view);
							case IntMeta(number):
								macro wordpress.hx.gutenberg.editor.PostMetaControl.OwnInt($v{field.key}, $label, $v{number}, $read, $write, $target);
							case BoolMeta(flag):
								macro wordpress.hx.gutenberg.editor.PostMetaControl.OwnBool($v{field.key}, $label, $v{flag}, $read, $write, $target);
						}
				}
			}
		];
		return
			macro @:pos(position) wordpress.hx.gutenberg.editor.PostMetaPanel.registerWithControls(wordpress.hx.gutenberg.editor.PluginName.literal($v{pluginName}),
				wordpress.hx.gutenberg.editor.PostTypeName.literal($v{postType}), @:pos(title.position)
			wordpress.hx.gutenberg.i18n.I18n.__($v{title.text}, $v{slug}), ${metaSettingsReader(slug, position)},
			([$a{entries}] : Array<wordpress.hx.gutenberg.editor.PostMetaControl<$metaType>>), ${metaFallbackHelp(slug)});
	}

	/**
		The record of a post type's meta that a meta panel reads and edits:
		a field per field of the class, an identifier that no keyword takes,
		optional, whose native name is its meta key, so that a key such as
		`new` reads as a field.
	**/
	static function metaRecordType(fields:Array<PluginPostMeta>, position:Position):ComplexType {
		return TAnonymous([
			for (field in fields)
				{
					name: field.field,
					pos: position,
					access: [AFinal],
					meta: [
						{name: ":optional", pos: position},
						{name: ":native", params: [macro $v{field.key}], pos: position}
					],
					kind: FVar(metaValueType(field.kind))
				}
		]);
	}

	/** The plugin owns the settings key, but its value comes from the editor and needs decoding. */
	static function metaSettingsReader(slug:String, position:Position):Expr {
		final optional:Metadata = [{name: ":optional", pos: position}];
		final settingsKey = PluginPlanRules.postMetaSettingsKey(slug);
		final settingsType:ComplexType = TAnonymous([
			{
				name: settingsKey,
				pos: position,
				access: [AFinal],
				meta: optional,
				kind: FVar(macro :genes.ts.Unknown)
			}
		]);
		final readSettings:Expr = {expr: EField(macro settings, settingsKey), pos: position};
		return macro @:pos(position) (settings:$settingsType) -> wordpress.hx.gutenberg.editor.PostMetaAccess.decode($readSettings);
	}

	/**
		One field of a meta panel as a `PostMetaField`. `shown` is false for a
		hidden field, whose label is not translated and whose number field's
		help text is empty: neither shows. The choices of a closed set have
		the labels of its constants in the class `owner`, translated too.
	**/
	static function metaFieldExpr(field:PluginPostMeta, owner:ClassType, metaType:ComplexType, slug:String, position:Position, shown:Bool):Expr {
		final key = field.key;
		final label = metaFieldLabel(field, slug, shown);
		final read = metaFieldReader(field, metaType, position);
		final write = metaFieldWriter(field, metaType, position);
		return switch field.kind {
			case StringMeta(text):
				macro wordpress.hx.gutenberg.editor.PostMetaField.TextMeta($v{key}, $label, $v{text}, $read, $write);
			case ChoiceMeta(word, _):
				final set = ClosedSet.ofField(owner, field.field);
				final constants = shown ? ClosedSet.constants(set) : [];
				final choices:Array<Expr> = [
					for (constant in constants) {
						final text = constantLabel(constant, ClosedSet.path(set) + "." + constant.name);
						macro {label: wordpress.hx.gutenberg.i18n.I18n.__($v{text}, $v{slug}), value: $v{constant.word}};
					}
				];
				macro wordpress.hx.gutenberg.editor.PostMetaField.ChoiceMeta($v{key}, $label, $v{word}, [$a{choices}], $read, $write);
			case IntMeta(number):
				final help = shown ? macro wordpress.hx.gutenberg.i18n.I18n.__("Enter a whole number from -2147483648 to 2147483647.", $v{slug}) : macro "";
				macro wordpress.hx.gutenberg.editor.PostMetaField.IntMeta($v{key}, $label, $v{number}, $help, $read, $write);
			case BoolMeta(flag):
				macro wordpress.hx.gutenberg.editor.PostMetaField.BoolMeta($v{key}, $label, $v{flag}, $read, $write);
		};
	}

	/** A field's label, translated with the plugin's text domain when it shows. */
	static function metaFieldLabel(field:PluginPostMeta, slug:String, shown:Bool):Expr {
		return shown ? macro wordpress.hx.gutenberg.i18n.I18n.__($v{field.label}, $v{slug}) : macro $v{field.label};
	}

	/** The function that reads a field from the meta record. */
	static function metaFieldReader(field:PluginPostMeta, metaType:ComplexType, position:Position):Expr {
		final read:Expr = {expr: EField(macro record, field.field), pos: position};
		return macro(record:$metaType) -> $read;
	}

	/** The function that makes the partial meta record that edits a field. */
	static function metaFieldWriter(field:PluginPostMeta, metaType:ComplexType, position:Position):Expr {
		final edit:Expr = {expr: EObjectDecl([{field: field.field, expr: macro value}]), pos: position};
		final valueType = metaValueType(field.kind);
		return macro(value:$valueType) -> ($edit : $metaType);
	}

	/**
		The public static member that an `editor` entry names, in a class of
		the editor package. The server compile sees that package as stand-in
		classes, so there the member must be one of a stand-in of it; the
		editor compile sees the markup package as stand-ins, which are never
		editor code.
	**/
	static function editorMember(target:Expr, label:String, kind:PluginEditorKind, ?roleText:String):{className:String, path:String} {
		// The editor package of the entry point, or else the one that the server compile sees as stand-ins.
		final entryPoint = Context.definedValue("wordpress-hx-entry-point");
		final local = Context.getLocalClass();
		final fallback = stubbedPackages.length > 0 ? stubbedPackages[0] : (local == null ? [] : local.get().pack).concat(["editor"]).join(".");
		final editor = isEditorCompile() || (entryPoint != null && entryPoint.length > 0) ? editorPackage(target.pos) : fallback;
		final role = roleText ?? "`" + label + "` " + (switch kind {
			case Sidebar: "view";
			case Store: "store";
			case OnLoad | MetaPanel: "function";
		});
		final typed = unwrap(Context.typeExpr(target));
		final written = PluginError.quote(ExprTools.toString(target));
		final resolved = switch typed.expr {
			case TField(_, FStatic(reference, field)): {owner: reference.get(), field: field.get()};
			case TFunction(_) if (kind != Store):
				PluginErrors.CallbackNotStaticMethod.fail(role + " is the anonymous function `" + written
					+ "`, which has no name that the editor script can register", target.pos);
			case _ if (kind != Store):
				PluginErrors.CallbackNotStaticMethod.fail(role + " `" + written + "` is not the name of a static method", target.pos);
			case _:
				PluginErrors.EditorMemberOutsidePackage.fail(role + " `" + written + "` is not a static field of a class", written, editor, target.pos);
		};
		final path = resolved.owner.pack.concat([resolved.owner.name, resolved.field.name]).join(".");
		final subject = role + " `" + path + "`";
		final stub = stubModule(resolved.owner);
		if (isEditorCompile() && stub != null) {
			final pack = Lambda.find(stubbedPackages, candidate -> StringTools.startsWith(stub, candidate + ".")) ?? resolved.owner.pack.join(".");
			PluginErrors.EditorMemberOutsidePackage.fail(subject + " is in the markup package `" + pack + "`, whose code runs only on the server", path,
				editor, target.pos);
		}
		// The server compiles see only the editor package as stand-ins.
		final inEditor = isEditorCompile() ? StringTools.startsWith(resolved.owner.module, editor + ".") : stub != null;
		if (!inEditor) {
			// A view script function runs on public pages, not in the editor; the editor package holds all the plugin's browser code.
			final holds = roleText == null ? "whose code runs in the browser" : "which holds the plugin's browser code";
			PluginErrors.EditorMemberOutsidePackage.fail(subject + " is outside the editor package `" + editor + "`, " + holds, path, editor, target.pos);
		}
		if (!resolved.field.isPublic) {
			PluginErrors.CallbackNotPublic.fail(subject + " is not `public`", resolved.field.name, target.pos);
		}
		final owner = resolved.owner;
		return {className: owner.name, path: owner.pack.concat([owner.name, resolved.field.name]).join(".")};
	}

	/** The options of `Editor.sidebar`. */
	static final SIDEBAR_OPTIONS = ["title", "postTypes", "name"];

	/**
		A sidebar's options, which the call has (`collectEditorEntry`): `title`,
		and optionally `postTypes` and `name`; `className` is the class of its
		view, for a fix.
	**/
	static function sidebarOptions(expression:Expr, label:String,
			className:String):{title:{text:String, position:Position}, postTypes:Array<{name:String, position:Position}>, name:Null<Expr>} {
		final position = expression.pos;
		final titleExample = "title: \"" + className + "\"";
		final entries = switch expression.expr {
			case EObjectDecl(entries): entries;
			case _:
				PluginErrors.OptionsNotObject.fail("`" + label + "` options are `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not an object literal",
					"{" + titleExample + "}", position);
		};
		var title:Null<{text:String, position:Position}> = null;
		var postTypes:Null<Array<{name:String, position:Position}>> = null;
		var name:Null<Expr> = null;
		final seen = new Map<String, Bool>();
		for (entry in entries) {
			if (seen.exists(entry.field)) {
				PluginErrors.OptionTwice.fail("`" + label + "` sets `" + entry.field + "` twice", entry.field, entry.expr.pos);
			}
			seen.set(entry.field, true);
			switch entry.field {
				case "title":
					final text = switch entry.expr.expr {
						case EConst(CString(text, _)): text;
						case _:
							PluginErrors.NotStringLiteral.fail("`"
								+ label
								+ "` `title` is `"
								+ PluginError.quote(ExprTools.toString(entry.expr))
								+ "`, not a string literal, so the editor script cannot translate it",
								titleExample, entry.expr.pos);
					};
					if (!PluginPlanRules.validSidebarTitle(text)) {
						PluginErrors.InvalidSidebarTitle.fail("`" + label + "` title `" + PluginError.quote(text) + "` " + sidebarTitleRule(text),
							suggestedSidebarTitle(text, className), entry.expr.pos);
					}
					title = {text: text, position: entry.expr.pos};
				case "postTypes":
					final values = switch entry.expr.expr {
						case EArrayDecl(values): values;
						case _:
							PluginErrors.PostTypesNotArrayLiteral.fail("`" + label + "` `postTypes` is `"
								+ PluginError.quote(ExprTools.toString(entry.expr)) + "`, not an array literal",
								"postTypes: [\"post\", \"page\"]", entry.expr.pos);
					};
					if (values.length == 0) {
						PluginErrors.PostTypesEmpty.fail("`" + label + "` `postTypes` lists no post type", entry.expr.pos);
					}
					final names:Array<{name:String, position:Position}> = [];
					for (value in values) {
						// A name in quotes, or a post type class of the plugin, `Post` or `Page`.
						final postType = switch value.expr {
							case EConst(CString(text, _)):
								warnOwnPostTypeByName(text, label, value.pos);
								text;
							case _: sidebarPostTypeReference(value, label);
						};
						if (!PluginPlanRules.validPostType(postType)) {
							PluginErrors.InvalidPostType.fail("`" + label + "` post type `" + PluginError.quote(postType) + "` " + postTypeRule(postType),
								suggestedPostType(postType), value.pos);
						}
						if (Lambda.exists(names, existing -> existing.name == postType)) {
							PluginErrors.PostTypeTwice.fail("`" + label + "` `postTypes` lists `" + postType + "` twice", postType, value.pos);
						}
						refuseEditorOfHidden(postType, label, "sidebars", "`" + ExprTools.toString(value) + "` from the `postTypes` of this `Editor.sidebar`",
							value.pos);
						names.push({name: postType, position: value.pos});
					}
					postTypes = names;
				case "name":
					name = entry.expr;
				case _:
					PluginErrors.UnknownOption.fail("`" + label + "` has no option `" + entry.field + "`", entry.field,
						PluginError.optionChoice(entry.field, SIDEBAR_OPTIONS, label), entry.expr.pos);
			}
		}
		if (title == null) {
			PluginErrors.OptionMissing.fail("`" + label + "` sets no `title`, the text that heads the sidebar and names it in the editor's Options menu",
				"title", titleExample, position);
		}
		return {title: title, postTypes: postTypes == null ? [] : postTypes, name: name};
	}

	/**
		Which part of the sidebar name rule `value` breaks: two or more words
		of lowercase letters and digits joined by hyphens, starting with a
		letter.
	**/
	static function sidebarNameRule(value:String):String {
		for (index in 0...value.length) {
			final character = value.charAt(index);
			if (!~/^[a-z0-9-]$/.match(character)) {
				return "has the character `" + PluginError.quote(character) + "`";
			}
		}
		if (!~/^[a-z]/.match(value)) {
			return "does not start with a lowercase letter";
		}
		if (value.indexOf("-") < 0) {
			return "is one word";
		}
		return "has two hyphens in a row or a hyphen at its end";
	}

	/** Which part of the sidebar title rule `value` breaks: 1 to 100 characters without control characters or spaces at either end. */
	static function sidebarTitleRule(value:String):String {
		if (value.length == 0) {
			return "is empty";
		}
		if (value.length > PluginPlanRules.MAX_SIDEBAR_TITLE) {
			return "has " + value.length + " characters, more than " + PluginPlanRules.MAX_SIDEBAR_TITLE;
		}
		for (index in 0...value.length) {
			final code = StringTools.fastCodeAt(value, index);
			if (code < 0x20 || code == 0x7f) {
				return "has the control character `" + PluginError.quote(value.charAt(index)) + "`";
			}
		}
		return "has a space at one end";
	}

	/** A sidebar title to suggest for `value`: without control characters or spaces at either end, cut to the longest title, or `className`. */
	static function suggestedSidebarTitle(value:String, className:String):String {
		final plain = StringTools.trim(~/[\x00-\x1f\x7f]+/g.replace(value, " "));
		final cut = StringTools.trim(plain.substr(0, PluginPlanRules.MAX_SIDEBAR_TITLE));
		return PluginError.quote(cut.length == 0 ? className : cut);
	}

	/** Which part of the post type rule `value` breaks: a lowercase letter, then up to 19 lowercase letters, digits or underscores. */
	static function postTypeRule(value:String):String {
		for (index in 0...value.length) {
			final character = value.charAt(index);
			if (!~/^[a-z0-9_]$/.match(character)) {
				return "has the character `" + PluginError.quote(character) + "`";
			}
		}
		if (!~/^[a-z]/.match(value)) {
			return value.length == 0 ? "is empty" : "does not start with a lowercase letter";
		}
		return "has " + value.length + " characters, more than " + PluginPlanRules.MAX_POST_TYPE;
	}

	/** A post type name to suggest for `value`: lowercase, every other character as `_`, starting with a letter, at most 20 characters. */
	static function suggestedPostType(value:String):String {
		final words = ~/^[^a-z]+/.replace(~/[^a-z0-9_]/g.replace(value.toLowerCase(), "_"), "");
		final name = words.substr(0, PluginPlanRules.MAX_POST_TYPE);
		return PluginPlanRules.validPostType(name) ? name : "post";
	}

	/**
		In the editor extensions script's compile, write the `editor` entries
		it registers, in order, as `<kind> <name>` lines, and in the view
		script's compile the view script functions it calls, as
		`<block name> <function>` lines, to `-D wordpress-hx-editor-plan`:
		wphx compares them with the plan's.
	**/
	static function writeEditorPlan(position:Position, lines:Array<String>):Void {
		final path = Context.definedValue("wordpress-hx-editor-plan");
		if (path == null || path.length == 0) {
			return;
		}
		if (FileSystem.exists(path)) {
			PluginErrors.WordPressHxDefect.fail("wphx asked Haxe to list what its editor compile registers in `"
				+ PluginError.quote(path)
				+ "`, which exists already", position);
		}
		File.saveContent(path, [for (entry in lines) entry + "\n"].join(""));
	}

	/**
		Refuses a translation in a static block's save view, and in the save of
		each `Blocks.deprecated` entry.

		Why: a static block's save view writes the HTML that the editor stores
		in the post. Translated there, the stored HTML holds the editor's
		language; WordPress validates a block by running save again, so a user
		with another language, or the same user after a language pack changes,
		sees the block as invalid.

		What/How: after typing, the body of each save function, with the
		functions written inside it and the initializers of the static fields
		it reads (such as `static final LABEL = tr("Label")`), must not call
		`@wordpress/i18n`'s `__`, `_x`, `_n` or `_nx`, which `tr` and `trn`
		write in the editor package and which an author may also call
		directly. An inline static field needs no extra step: Haxe puts its
		value in the save body. Functions that a save view calls are not
		checked.
	**/
	static function refuseTranslatedSaves(name:String, save:Null<Expr>, deprecations:Null<Expr>):Void {
		final views:Array<{view:Expr, label:String}> = [];
		if (save != null) {
			views.push({view: save, label: "The save view of `" + name + "`"});
		}
		if (deprecations != null) {
			switch deprecations.expr {
				case EArrayDecl(values):
					for (value in values) {
						switch value.expr {
							case ECall(_, [_, {expr: EObjectDecl(entries)}]):
								for (entry in entries) {
									if (entry.field == "save") {
										views.push({view: entry.expr, label: "A deprecated save view of `" + name + "`"});
									}
								}
							case _:
						}
					}
				case _:
			}
		}
		for (entry in views) {
			final field = switch unwrap(Context.typeExpr(entry.view)).expr {
				case TField(_, FStatic(_, reference)): reference;
				case _: null;
			};
			if (field == null) {
				continue;
			}
			final label = entry.label;
			Context.onAfterTyping(_ -> {
				final body = field.get().expr();
				if (body != null) {
					refuseTranslation(body, label, []);
				}
			});
		}
	}

	static function refuseTranslation(expression:TypedExpr, label:String, read:Array<String>):Void {
		switch expression.expr {
			case TCall({expr: TField(_, FStatic(owner, member))}, arguments)
				if (GETTEXT.indexOf(member.toString()) >= 0 && owner.get().module == "wordpress.hx.gutenberg.i18n.I18n"):
				final text = arguments.length == 0 ? null : constantString(arguments[0]);
				PluginErrors.TranslatedSaveView.fail(label
					+ " translates "
					+ (text == null ? "its text" : "`\"" + PluginError.quote(text) + "\"`")
					+ "; the saved HTML would hold the editor's language, and readers of another language would see the block as invalid",
					expression.pos);
			case TField(_, FStatic(owner, member)) if (read.indexOf(owner.toString() + "." + member.toString()) < 0):
				// A static field the save view reads: its initializer runs once, but its value lands in the saved HTML.
				read.push(owner.toString() + "." + member.toString());
				final field = member.get();
				final initializer = switch field.kind {
					case FVar(_, _): field.expr();
					case FMethod(_): null;
				};
				if (initializer != null) {
					refuseTranslation(initializer, label + " reads `" + owner.get().name + "." + field.name + "`, whose initializer", read);
				}
			case _:
		}
		TypedExprTools.iter(expression, child -> refuseTranslation(child, label, read));
	}

	/** `@wordpress/i18n`'s translation functions, as `wordpress.hx.gutenberg.i18n.I18n` declares them. */
	static final GETTEXT = ["__", "_x", "_n", "_nx"];

	/** `Blocks.deprecated(Old, {...})` entries as the Gutenberg builder's `StaticBlock.deprecated` markers, at the same positions. */
	static function deprecationsForBuilder(expression:Expr):Expr {
		return switch expression.expr {
			case EArrayDecl(values): {
					expr: EArrayDecl([
						for (value in values)
							switch value.expr {
								// In a display request, an entry without options yet, which the builder would refuse (`editorRegistration`).
								case ECall({expr: EField(_, "deprecated")}, arguments) if (arguments.length < 2 && isDisplayRequest()):
									continue;
								case ECall({expr: EField(_, "deprecated"), pos: calleePosition}, arguments):
									{expr: ECall(macro @:pos(calleePosition) wordpress.hx.gutenberg.block.StaticBlock.deprecated, arguments), pos: value.pos};
								case _:
									value;
							}
					]),
					pos: expression.pos
				};
			case _: expression;
		};
	}
	#end

	#if macro
	static function readOptions(options:ExprOf<PluginOptions>, values:Map<String, String>):CollectedOptions {
		return switch options.expr {
			case EObjectDecl(fields):
				var hooks:Null<Array<Collected<PluginHook>>> = null;
				var routes:Null<Array<Collected<PluginRoute>>> = null;
				var settingsPages:Null<Array<Collected<PluginSettingsPage>>> = null;
				var namespaceExpr:Null<Expr> = null;
				// The header values and the REST namespace first, so a settings page can
				// take the plugin's name as its title and routes carry the namespace; then
				// the settings, wherever they are written, because a hook callback or
				// route handler may take a settings class.
				for (field in fields) {
					if (field.field == "restNamespace") {
						if (namespaceExpr != null) {
							PluginErrors.OptionTwice.fail("`WordPress.plugin` sets `restNamespace` twice", "restNamespace", field.expr.pos);
						}
						namespaceExpr = field.expr;
						restNamespace = checkedRestNamespace(field.expr);
						continue;
					}
					if (field.field == "settings"
						|| field.field == "postTypes"
						|| field.field == "taxonomies"
						|| field.field == "notices"
						|| field.field == "adminPages"
						|| field.field == "hooks"
						|| field.field == "routes"
						|| field.field == "blocks"
						|| field.field == "editor"
						|| field.field == "externPhp"
						|| LIFECYCLE_OPTIONS.indexOf(field.field) >= 0) {
						continue;
					}
					if (pluginOptions().indexOf(field.field) < 0) {
						PluginErrors.UnknownOption.fail("`WordPress.plugin` has no option `" + field.field + "`", field.field,
							PluginError.optionChoice(field.field, pluginOptions(), "WordPress.plugin"), field.expr.pos);
					}
					final value = switch field.expr.expr {
						case EConst(CString(source, _)): source;
						case _: PluginErrors.NotStringLiteral.fail("`WordPress.plugin` `"
								+ field.field
								+ "` is `"
								+ PluginError.quote(ExprTools.toString(field.expr))
								+ "`, not a string literal",
								field.field
								+ ": \""
								+ (field.field == "updateUri" ? exampleUpdateUri() : values.get(field.field))
								+ "\"", field.expr.pos);
					};
					if (field.field == "updateUri" && !PluginPlanRules.validUpdateUri(value)) {
						final secure = StringTools.startsWith(value, "http://") ? "https://" + value.substr("http://".length) : "";
						PluginErrors.UpdateUriNotHttps.fail("`updateUri` is `"
							+ PluginError.quote(value)
							+ "`, which "
							+ (StringTools.startsWith(value, "https://") ? "has no valid host after `https://`" : "does not start with `https://`"),
							PluginPlanRules.validUpdateUri(secure) ? secure : exampleUpdateUri(), field.expr.pos);
					}
					values.set(field.field, value);
				}
				pluginName = values.get("name");
				for (field in fields) {
					if (field.field == "settings") {
						if (settingsPages != null) {
							PluginErrors.OptionTwice.fail("`WordPress.plugin` sets `settings` twice", "settings", field.expr.pos);
						}
						settingsPages = collectSettingsPages(field.expr);
						declaredPages = [for (page in settingsPages) page.value];
					}
				}
				var postTypes:Null<Array<Collected<PluginPostType>>> = null;
				editorPostTypeNames = [];
				editorPostTypeLabels = [];
				for (field in fields) {
					if (field.field == "postTypes") {
						if (postTypes != null) {
							PluginErrors.OptionTwice.fail("`WordPress.plugin` sets `postTypes` twice", "postTypes", field.expr.pos);
						}
						postTypes = collectPostTypes(field.expr);
						declaredPostTypes = [for (postType in postTypes) postType.value];
						readEditorPostTypes(field.expr);
					}
				}
				var taxonomies:Null<Array<Collected<PluginTaxonomy>>> = null;
				for (field in fields) {
					if (field.field == "taxonomies") {
						if (taxonomies != null) {
							PluginErrors.OptionTwice.fail("`WordPress.plugin` sets `taxonomies` twice", "taxonomies", field.expr.pos);
						}
						taxonomies = collectTaxonomies(field.expr);
					}
				}
				for (field in fields) {
					if (field.field == "hooks") {
						if (hooks != null) {
							PluginErrors.OptionTwice.fail("`WordPress.plugin` sets `hooks` twice", "hooks", field.expr.pos);
						}
						hooks = collectHooks(field.expr);
					}
					if (field.field == "routes") {
						if (routes != null) {
							PluginErrors.OptionTwice.fail("`WordPress.plugin` sets `routes` twice", "routes", field.expr.pos);
						}
						if (namespaceExpr == null && RestRules.coreNamespace(restNamespace)) {
							PluginErrors.CoreRestNamespace.fail("The routes would use the REST namespace `"
								+ restNamespace
								+ "`, the plugin slug and `/v1`, where WordPress 7.0 registers its own routes",
								restNamespace.split("/")[0]
								+ "-plugin/v1", field.expr.pos);
						}
						routes = collectRoutes(field.expr);
					}
				}
				// After the settings: a notice's message function may take settings classes, and its screens name settings pages.
				var notices:Null<Array<Collected<PluginAdminNotice>>> = null;
				for (field in fields) {
					if (field.field == "notices") {
						if (notices != null) {
							PluginErrors.OptionTwice.fail("`WordPress.plugin` sets `notices` twice", "notices", field.expr.pos);
						}
						notices = collectNotices(field.expr);
					}
				}
				var adminPages:Null<Array<Collected<PluginAdminPage>>> = null;
				for (field in fields) {
					if (field.field == "adminPages") {
						if (adminPages != null) {
							PluginErrors.OptionTwice.fail("`WordPress.plugin` sets `adminPages` twice", "adminPages", field.expr.pos);
						}
						adminPages = AdminPageMacros.collect(field.expr);
					}
				}
				var blocks:Null<Array<Collected<PluginBlock>>> = null;
				for (field in fields) {
					if (field.field == "blocks") {
						if (blocks != null) {
							PluginErrors.OptionTwice.fail("`WordPress.plugin` sets `blocks` twice", "blocks", field.expr.pos);
						}
						blocks = collectBlocks(field.expr);
					}
				}
				var editor:Null<Array<Collected<PluginEditorExtension>>> = null;
				for (field in fields) {
					if (field.field == "editor") {
						if (editor != null) {
							PluginErrors.OptionTwice.fail("`WordPress.plugin` sets `editor` twice", "editor", field.expr.pos);
						}
						editor = collectEditor(field.expr);
					}
				}
				if (namespaceExpr != null && (routes == null || routes.length == 0)) {
					PluginErrors.RestNamespaceWithoutRoutes.fail("`WordPress.plugin` sets `restNamespace` to `" + restNamespace + "` but declares no routes",
						namespaceExpr.pos);
				}
				var externPhp:Null<Array<String>> = null;
				for (field in fields) {
					if (field.field == "externPhp") {
						if (externPhp != null) {
							PluginErrors.OptionTwice.fail("`WordPress.plugin` sets `externPhp` twice", "externPhp", field.expr.pos);
						}
						externPhp = collectExternPhp(field.expr);
					}
				}
				final lifecycle = collectLifecycle(fields, declaredPages.length > 0);
				{
					hooks: hooks == null ? [] : hooks,
					routes: routes == null ? [] : routes,
					settingsPages: settingsPages == null ? [] : [for (page in settingsPages) page.value],
					postTypes: postTypes == null ? [] : postTypes,
					taxonomies: taxonomies == null ? [] : taxonomies,
					blocks: blocks == null ? [] : blocks,
					editor: editor == null ? [] : editor,
					lifecycle: lifecycle.value,
					lifecycleCallbacks: lifecycle.callbacks,
					notices: notices == null ? [] : notices,
					adminPages: adminPages == null ? [] : adminPages,
					externPhp: externPhp ?? []
				};
			case EConst(CIdent("null")):
				noOptions();
			case _:
				PluginErrors.OptionsNotObject.fail("`WordPress.plugin` options are `" + PluginError.quote(ExprTools.toString(options))
					+ "`, not an object literal",
					"WordPress.plugin({name: \"" + values.get("name") + "\"})", options.pos);
		};
	}

	/** The lifecycle options of `WordPress.plugin`, read after the settings: an activation or deactivation callback may take settings classes. */
	static final LIFECYCLE_OPTIONS = ["onActivate", "onDeactivate", "onUninstall", "keepDataOnUninstall"];

	/** What a declaration without options collects. */
	static function noOptions():CollectedOptions {
		return {
			hooks: [],
			routes: [],
			settingsPages: [],
			postTypes: [],
			taxonomies: [],
			blocks: [],
			editor: [],
			lifecycle: {
				activate: null,
				deactivate: null,
				uninstall: null,
				keepDataOnUninstall: false
			},
			lifecycleCallbacks: [],
			notices: [],
			adminPages: [],
			externPhp: []
		};
	}

	/**
		The plugin's `onActivate`, `onDeactivate`, `onUninstall`, and
		`keepDataOnUninstall` options. `hasSettings` says whether the plugin
		declares settings, whose options uninstalling deletes.
	**/
	static function collectLifecycle(fields:Array<ObjectField>, hasSettings:Bool):{value:PluginLifecycle, callbacks:Array<Collected<PluginHookCallback>>} {
		final declared = new Map<String, Expr>();
		for (field in fields) {
			if (LIFECYCLE_OPTIONS.indexOf(field.field) >= 0) {
				if (declared.exists(field.field)) {
					PluginErrors.OptionTwice.fail("`WordPress.plugin` sets `" + field.field + "` twice", field.field, field.expr.pos);
				}
				declared.set(field.field, field.expr);
			}
		}
		final callbacks:Array<Collected<PluginHookCallback>> = [];
		function collect(option:String, argument:Null<String>):Null<PluginHookCallback> {
			final expression = declared.get(option);
			if (expression == null) {
				return null;
			}
			final callback = lifecycleCallback(expression, option, argument);
			callbacks.push({value: callback, position: expression.pos});
			return callback;
		}
		final activate = collect("onActivate", "networkWide");
		final deactivate = collect("onDeactivate", "networkDeactivating");
		final uninstall = collect("onUninstall", null);
		final keep = declared.get("keepDataOnUninstall");
		final keepData = keep == null ? false : switch keep.expr {
			case EConst(CIdent("true")): true;
			case EConst(CIdent("false")): false;
			case _: PluginErrors.KeepDataNotLiteral.fail("`keepDataOnUninstall` is `" + PluginError.quote(ExprTools.toString(keep))
					+ "`, not the literal `true` or `false`", keep.pos);
		};
		if (keep != null && keepData && !hasSettings) {
			PluginErrors.KeepDataWithoutSettings.fail("`keepDataOnUninstall` is `true`, but the plugin declares no settings to keep", keep.pos);
		}
		return {
			value: {
				activate: activate,
				deactivate: deactivate,
				uninstall: uninstall,
				keepDataOnUninstall: keepData
			},
			callbacks: callbacks
		};
	}

	/**
		One lifecycle callback: a public static method of the plugin's Haxe
		runtime that returns Void. WordPress passes an activation or
		deactivation callback one Bool, named `argument`, which the method
		may take, followed by settings classes, as a hook callback does.
		uninstall.php passes an uninstall callback nothing (`argument` null).
	**/
	static function lifecycleCallback(expression:Expr, option:String, argument:Null<String>):PluginHookCallback {
		final role = "`" + option + "` callback";
		final method = staticMethod(expression, role);
		final subject = role + " `" + method.display + "`";
		final markup = markupPackage();
		if (markup != null && inMarkupPackage(method.className)) {
			PluginErrors.CallbackInMarkupPackage.fail(subject + " is in the markup package `" + markup + "`, which only renders HTML", method.display, markup,
				expression.pos);
		}
		final local = Context.getLocalClass();
		final editor = local == null ? null : local.get().pack.concat(["editor"]).join(".");
		if (editor != null && StringTools.startsWith(method.className, editor + ".")) {
			PluginErrors.CallbackInEditorPackage.fail(subject + " is in the editor package `" + editor + "`, which runs in the browser", method.display,
				editor, expression.pos);
		}
		if (!isVoid(method.result)) {
			PluginErrors.IgnoredResult.fail(subject + " returns `" + PluginError.typeText(method.result) + "`, which WordPress ignores", method.display,
				expression.pos);
		}
		if (argument == null) {
			if (method.arguments.length > 0) {
				PluginErrors.UninstallTakesParameters.fail(subject + " takes " + count(method.arguments.length, "parameter")
					+ ", but `uninstall.php` passes none", method.display, expression.pos);
			}
			return {
				className: method.className,
				methodName: method.methodName,
				parameters: [],
				settings: [],
				returnType: HookVoid,
				location: method.location
			};
		}
		// The action WordPress fires for the plugin in its default folder: activate_<slug>/<slug>.php.
		final slug = Context.definedValue("wordpress-hx-project-id");
		final contract:HookContract = {
			name: (option == "onActivate" ? "activate_" : "deactivate_") + slug + "/" + slug + ".php",
			isFilter: false,
			arguments: [{name: argument, t: Context.getType("Bool")}],
			result: Context.getType("Void"),
			declaration: null
		};
		final checked = checkParameters(method.arguments, contract, role, method.display, expression.pos);
		return {
			className: method.className,
			methodName: method.methodName,
			parameters: checked.parameters,
			settings: checked.settings,
			returnType: HookVoid,
			location: method.location
		};
	}

	/**
		Hook callbacks, lifecycle callbacks, route handlers, and permission
		checks become methods of one PHP adapter class, and PHP method names
		are case-insensitive. Hook callbacks are checked against each other
		when collected; this checks lifecycle callbacks and routes against
		them and each other, whichever option comes first.
	**/
	static function checkAdapterNames(options:CollectedOptions):Void {
		final owners = new Map<String, String>();
		final positions = new Map<String, Position>();
		for (hook in options.hooks) {
			owners.set(PhpTargetRules.adapterMethodKey(hook.value.callback.methodName), qualified(hook.value.callback));
			positions.set(PhpTargetRules.adapterMethodKey(hook.value.callback.methodName), hook.position);
		}
		// A method that is a hook callback too shares its adapter method.
		for (callback in options.lifecycleCallbacks) {
			final name = PhpTargetRules.adapterMethodKey(callback.value.methodName);
			final owner = owners.get(name);
			if (owner != null && owner != qualified(callback.value)) {
				refuseSameMethodName("`" + owner + "` and the lifecycle callback `" + qualified(callback.value) + "`", owner, qualified(callback.value),
					callback.position);
			}
			refuseLifecycleAfterSave(options, callback);
			owners.set(name, qualified(callback.value));
			positions.set(name, callback.position);
		}
		for (collectedRoute in options.routes) {
			final route = collectedRoute.value;
			final handler = qualified(route.handler);
			final handlerName = PhpTargetRules.adapterMethodKey(route.handler.methodName);
			final handlerOwner = owners.get(handlerName);
			if (handlerOwner != null && handlerOwner != handler) {
				refuseSameMethodName("`" + handlerOwner + "` and the REST handler `" + handler + "`", handlerOwner, handler, collectedRoute.position);
			}
			owners.set(handlerName, handler);
			positions.set(handlerName, collectedRoute.position);
		}
		for (route in options.routes) {
			switch route.value.permission {
				case RoutePublic:
				case RouteCapability(capability):
					final method = PhpTargetRules.permissionMethod(capability);
					final owner = owners.get(method);
					if (owner != null && owner != method) {
						refuseGeneratedMethodName(owner, method, "the method that the generated PHP declares to check the capability `" + capability + "`",
							route.position);
					}
					owners.set(method, method);
			}
		}
		for (method in PhpTargetRules.abilityMethods([for (route in options.routes) route.value])) {
			final owner = owners.get(method);
			final position = positions.get(method);
			if (owner != null && position != null) {
				refuseGeneratedMethodName(owner, method, "a method that the generated PHP declares for the plugin's abilities", position);
			}
		}
		if (options.settingsPages.length > 0) {
			var generated = PhpTargetRules.settingsRegistrationMethods();
			for (page in options.settingsPages) {
				generated = generated.concat(PhpTargetRules.settingsPageMethods(page.slug, [for (setting in page.settings) setting.name],
					page.introLoader != null));
			}
			for (method in generated) {
				final owner = owners.get(method);
				final position = positions.get(method);
				if (owner != null && position != null) {
					refuseGeneratedMethodName(owner, method, "a method that the generated PHP declares for the plugin's settings", position);
				}
			}
		}
		if (options.postTypes.length > 0 || options.taxonomies.length > 0) {
			var generated = PhpTargetRules.contentRegistrationMethods(options.postTypes.length > 0, options.taxonomies.length > 0);
			for (postType in options.postTypes) {
				generated = generated.concat(PhpTargetRules.postMetaMethods(postType.value.name, [for (meta in postType.value.meta) meta.field],
					Lambda.exists(postType.value.meta, meta -> meta.capability != null)));
			}
			for (method in generated) {
				final owner = owners.get(method);
				final position = positions.get(method);
				if (owner != null && position != null) {
					refuseGeneratedMethodName(owner, method, "a method that the generated PHP declares for the plugin's post types and taxonomies", position);
				}
			}
		}
		for (notice in options.notices) {
			final method = PhpTargetRules.noticeMethod(notice.value.message.methodName);
			final owner = owners.get(PhpTargetRules.adapterMethodKey(method));
			if (owner != null) {
				refuseGeneratedMethodName(owner, method,
					"the method that the generated PHP declares to show the admin notice of `" + qualified(notice.value.message) + "`",
					positions.get(PhpTargetRules.adapterMethodKey(method)) ?? notice.position);
			}
		}
		final pageMethods = PhpTargetRules.adminPageMethods([
			for (page in options.adminPages)
				{slug: page.value.slug, loads: page.value.loader != null, actions: [for (action in page.value.actions) action.name]}
		], [for (postType in options.postTypes) postType.value.name]);
		for (method in pageMethods) {
			final owner = owners.get(method);
			final position = positions.get(method);
			if (owner != null && position != null) {
				refuseGeneratedMethodName(owner, method, "a method that the generated PHP declares for the plugin's admin pages", position);
			}
		}
		for (block in options.blocks) {
			if (block.value.render == null) {
				continue;
			}
			final method = PhpTargetRules.renderMethod(block.value.name);
			final owner = owners.get(PhpTargetRules.adapterMethodKey(method));
			if (owner != null) {
				refuseGeneratedMethodName(owner, method, "the method that the generated PHP declares to render the block `" + block.value.name + "`",
					block.position);
			}
			final render = block.value.render;
			if (render != null && render.loader != null) {
				final loadMethod = PhpTargetRules.loadMethod(block.value.name);
				final loadOwner = owners.get(PhpTargetRules.adapterMethodKey(loadMethod));
				if (loadOwner != null) {
					refuseGeneratedMethodName(loadOwner, loadMethod,
						"the method that the generated PHP declares to call the loader of the block `" + block.value.name + "`", block.position);
				}
			}
		}
		if (options.routes.length > 0) {
			final contract = restApiInitContract();
			if (contract == null || contract.isFilter || contract.name != "rest_api_init") {
				PluginErrors.WordPressHxDefect.fail("`wordpresshx.WordPress.Hooks` has no reviewed `rest_api_init` action, which REST routes need",
					options.routes[0].position);
			}
		}
	}

	/**
		Report two callbacks, `first` and `second`, whose names give one method
		of the generated PHP. `lead` names both; the fix renames `second`, the
		one at `position`.
	**/
	static function refuseSameMethodName(lead:String, first:String, second:String, position:Position):Void {
		final firstName = first.substr(first.lastIndexOf(".") + 1);
		final secondName = second.substr(second.lastIndexOf(".") + 1);
		final reason = firstName == secondName ? "" : ", because PHP method names ignore case";
		PluginErrors.SameMethodName.fail(lead + " would both become the method `" + firstName + "` of the generated PHP" + reason, second,
			renamedMethod(secondName), position);
	}

	/**
		Report the callback `owner`, whose name is the name of `method`, which
		the generated PHP declares for itself as `what` says.
	**/
	static function refuseGeneratedMethodName(owner:String, method:String, what:String, position:Position):Void {
		final reason = owner.substr(owner.lastIndexOf(".") + 1) == method ? "" : ", and PHP method names ignore case";
		PluginErrors.MethodNameTaken.fail("`" + owner + "` has the name of `" + method + "`, " + what + reason, owner,
			renamedMethod(owner.substr(owner.lastIndexOf(".") + 1)), position);
	}

	/**
		A method name to suggest in place of `name`: its words in camel case
		when it has underscores, such as `canRead` for `can_read`, else the
		name and `Callback`, such as `renderCardCallback`.
	**/
	static function renamedMethod(name:String):String {
		final camel = variableName(name);
		return name.indexOf("_") >= 0 && camel.toLowerCase() != name.toLowerCase() ? camel : name + "Callback";
	}

	/** The reviewed `Hooks.restApiInit` contract that route registration relies on. */
	static function restApiInitContract():Null<HookContract> {
		final hooks = switch Context.getType("wordpresshx.WordPress.Hooks") {
			case TInst(reference, _): reference.get();
			case _: return null;
		};
		for (field in hooks.statics.get()) {
			if (field.name == "restApiInit") {
				final reference = fieldReference(field);
				return reference == null ? null : reviewedContract(reference, field);
			}
		}
		return null;
	}

	/** A post type to show in a fix. */
	static inline final POST_TYPE_EXAMPLE = "PostTypes.of(Task)";

	/** The options of `PostTypes.of`. */
	static final POST_TYPE_OPTIONS = [
		"name",
		"urlSlug",
		"singular",
		"plural",
		"supports",
		"hierarchical",
		"hasArchive",
		"hiddenFromVisitors",
		"menuIcon",
		"sanitize",
		"auth"
	];

	/** Type each listed post type in source order; that order is the order of registration. */
	static function collectPostTypes(expression:Expr):Array<Collected<PluginPostType>> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _:
				final written = PluginError.quote(ExprTools.toString(expression));
				PluginErrors.ListNotArrayLiteral.fail("`postTypes` is `" + written + "`, not an array literal", "postTypes",
					"postTypes: [" + POST_TYPE_EXAMPLE + "]", expression.pos);
		};
		final types:Array<Collected<PluginPostType>> = [];
		for (entry in entries) {
			// One report for both refusals: an entry that is not such a call, and one that types without collecting exactly one.
			final before = types.length;
			if (isCall(entry, "of")) {
				postTypeCollection = types;
				final typed = Context.typeExpr(entry);
				postTypeCollection = null;
				if (types.length == before + 1 && isMarker(typed, "PostTypeRegistration")) {
					continue;
				}
			}
			PluginErrors.ListEntryNotDeclaration.fail("`postTypes` entry `" + PluginError.quote(ExprTools.toString(entry)) + "` is not a `PostTypes.of` call",
				POST_TYPE_EXAMPLE, entry.pos);
		}
		return types;
	}

	/**
		One `PostTypes.of` call: the post type class, its post meta, and the
		options, each checked where it is written. The derived names follow
		`PluginPlanRules`: the post type name, the URL slug, the labels, and
		the meta keys.
	**/
	public static function collectPostType(typeExpr:Null<Expr>, options:Null<Expr>):Expr {
		if (isDisplayRequest()) {
			return displayed([typeExpr].concat(displayedPostTypeOptions(options)), macro wordpresshx.WordPress.PostTypeRegistration.collected);
		}
		final position = Context.currentPos();
		final types = postTypeCollection;
		if (types == null) {
			PluginErrors.DeclarationOutsideList.fail("`PostTypes.of` is called outside the `postTypes` of `WordPress.plugin`, so it adds no post type",
				"PostTypes.of", "postTypes", position);
		}
		refuseEmptyCall("PostTypes.of", [typeExpr, options], POST_TYPE_EXAMPLE);
		final owner = recordClass(typeExpr, POST_TYPE_CLASS);
		final className = owner.pack.concat([owner.name]).join(".");
		final subject = "Post type class `" + className + "`";
		final written = PluginError.quote(ExprTools.toString(typeExpr));
		final pluginSlug = requiredDefine("wordpress-hx-project-id", position);
		for (existing in types) {
			if (existing.value.className == className) {
				PluginErrors.PostTypeListedTwice.fail(subject + " is listed twice in `postTypes`, and each post type class is one post type", written,
					typeExpr.pos);
			}
		}
		if (!PluginPlanRules.validPostTypeClass(owner.name)) {
			PluginErrors.PostTypeClassName.fail(subject
				+ " "
				+ postTypeClassRule(owner.name)
				+ ", and a post type class's name gives its post type name and URL slug", className,
				postTypeClassName(owner.name), owner.pos);
		}
		final values = new Map<String, Expr>();
		if (options != null && !isNullLiteral(options)) {
			switch options.expr {
				case EObjectDecl(fields):
					for (field in fields) {
						if (POST_TYPE_OPTIONS.indexOf(field.field) < 0) {
							PluginErrors.UnknownOption.fail("`PostTypes.of` has no option `" + field.field + "`", field.field,
								PluginError.optionChoice(field.field, POST_TYPE_OPTIONS, "PostTypes.of"), field.expr.pos);
						}
						if (values.exists(field.field)) {
							PluginErrors.OptionTwice.fail("`PostTypes.of` sets `" + field.field + "` twice", field.field, field.expr.pos);
						}
						values.set(field.field, field.expr);
					}
				case _:
					PluginErrors.OptionsNotObject.fail("`PostTypes.of` options are `" + PluginError.quote(ExprTools.toString(options))
						+ "`, not an object literal",
						"PostTypes.of(" + written + ", {plural: \"" + PluginPlanRules.postTypeSingular(className) + "s\"})", options.pos);
			}
		}
		final name = postTypeName(values.get("name"), subject, className, pluginSlug, typeExpr.pos);
		for (existing in types) {
			if (existing.value.name == name) {
				final problem = "Post types `" + existing.value.className + "` and `" + className + "` both have the name `" + name
					+ "`, and WordPress keeps one post type per name";
				final nameExpr = values.get("name");
				PluginErrors.PostTypeNameTwice.fail(problem, className, freePostTypeName(pluginSlug, className, [for (other in types) other.value.name]),
					nameExpr == null ? typeExpr.pos : nameExpr.pos);
			}
		}
		final hiddenFromVisitors = postTypeFlag(values.get("hiddenFromVisitors"), "hiddenFromVisitors");
		final reservedHook = PluginPlanRules.reservedRestSaveHook(name, hiddenFromVisitors);
		if (reservedHook != null) {
			final nameExpr = values.get("name");
			PluginErrors.ReservedPostTypeName.fail(subject + " uses the name `" + name + "`, which would reuse the WordPress REST hook `" + reservedHook + "`",
				freePostTypeName(pluginSlug, className, [for (other in types) other.value.name]), nameExpr == null ? typeExpr.pos : nameExpr.pos);
		}
		// A hidden type has no address: `refuseShownOptions` refuses the option, and nothing can have the same one.
		final slug = hiddenFromVisitors ? PluginPlanRules.postTypeSlug(className) : contentUrlSlug(values.get("urlSlug"), "PostTypes.of", subject, className,
			pluginSlug, typeExpr.pos, urlSlugs([for (other in types) other.value], []));
		final singularExpr = values.get("singular");
		final singular = singularExpr == null ? PluginPlanRules.postTypeSingular(className) : postTypeText(singularExpr, "singular",
			PluginPlanRules.postTypeSingular(className));
		final pluralExpr = values.get("plural");
		final plural = pluralExpr == null ? singular + "s" : postTypeText(pluralExpr, "plural", singular + "s");
		if (pluralExpr == null && !PluginPlanRules.validDisplayText(plural)) {
			PluginErrors.DisplayTextNotPlain.fail("The plural of the post type `" + name + "`, `" + PluginError.quote(plural) + "`, " + displayRule(plural),
				plainText(plural, "Items"), singularExpr == null ? typeExpr.pos : singularExpr.pos);
		}
		final hierarchical = postTypeFlag(values.get("hierarchical"), "hierarchical");
		final hasArchive = postTypeFlag(values.get("hasArchive"), "hasArchive");
		if (hiddenFromVisitors) {
			refuseShownOptions(values);
			TypedReadMacros.refuseLinks(className);
		}
		final menuIcon = postTypeIcon(values.get("menuIcon"));
		final collected = postMetaFields(owner, className, pluginSlug);
		final fieldNames = [for (meta in collected) meta.value.field];
		if (fieldNames.length == 0) {
			for (option in ["sanitize", "auth"]) {
				final optionExpr = values.get(option);
				if (optionExpr != null) {
					PluginErrors.MetaOptionWithoutFields.fail("`PostTypes.of` sets `" + option + "`, but the post type class `" + className
						+ "` has no fields, so the post type has no meta",
						option, optionExpr.pos);
				}
			}
		}
		final sanitizers = sanitizerExprs(values.get("sanitize"), fieldNames, owner.name);
		final capabilities = authExprs(values.get("auth"), fieldNames, owner.name);
		final meta:Array<PluginPostMeta> = [
			for (entry in collected) {
				final field = entry.value;
				final sanitizeExpr = sanitizers.get(field.field);
				final capabilityExpr = capabilities.get(field.field);
				{
					field: field.field,
					key: field.key,
					namedKey: field.namedKey,
					label: field.label,
					kind: field.kind,
					sanitize: sanitizeExpr == null ? null : sanitizer(sanitizeExpr, owner.name + "." + field.field, PluginPlanRules.metaValue(field.kind),
						ClosedSet.ofField(owner, field.field)),
					capability: capabilityExpr == null ? null : authCapability(capabilityExpr, owner.name + "." + field.field),
					location: field.location
				};
			}
		];
		final supportsExpr = values.get("supports");
		final supports = supportsExpr == null ? [SupportsTitle, SupportsEditor] : postTypeSupports(supportsExpr);
		if (meta.length > 0 && supports.indexOf(SupportsCustomFields) < 0) {
			supports.push(SupportsCustomFields);
		}
		types.push({
			value: {
				className: className,
				name: name,
				namedType: values.exists("name"),
				slug: slug,
				namedSlug: values.exists("urlSlug"),
				singular: singular,
				plural: plural,
				supports: supports,
				hierarchical: hierarchical,
				hasArchive: hasArchive,
				hiddenFromVisitors: hiddenFromVisitors,
				menuIcon: menuIcon,
				meta: meta,
				location: sourceLocation(position)
			},
			position: typeExpr.pos
		});
		return macro wordpresshx.WordPress.PostTypeRegistration.collected;
	}

	/**
		Refuses the options that show the posts of a type with
		`hiddenFromVisitors`. A comment is one: WordPress's feed of comments
		and its Latest Comments block show those on a post of any type.
	**/
	static function refuseShownOptions(values:Map<String, Expr>):Void {
		final archive = values.get("hasArchive");
		if (archive != null && postTypeFlag(archive, "hasArchive")) {
			PluginErrors.HiddenPostTypeShown.fail("`PostTypes.of` sets `hasArchive` and `hiddenFromVisitors`, but an archive is a page that lists the posts to visitors",
				"hasArchive",
				archive.pos);
		}
		final urlSlug = values.get("urlSlug");
		if (urlSlug != null) {
			PluginErrors.HiddenPostTypeShown.fail("`PostTypes.of` sets `urlSlug` and `hiddenFromVisitors`, but a hidden post type has no pages, so it has no URL",
				"urlSlug", urlSlug.pos);
		}
		final supports = values.get("supports");
		if (supports != null) {
			final features = postTypeSupports(supports);
			switch supports.expr {
				case EArrayDecl(entries):
					for (index => feature in features) {
						if (feature == SupportsComments || feature == SupportsTrackbacks) {
							final written = PluginError.quote(ExprTools.toString(entries[index]));
							PluginErrors.HiddenPostTypeShown.fail("`PostTypes.of` `supports` lists `"
								+ written
								+ "`, but the post type is `hiddenFromVisitors`, and the site shows the comments on any published post",
								written, entries[index].pos);
						}
					}
				case _:
			}
		}
	}

	/**
		The option values of a `PostTypes.of` call in a display request, each
		with the type that a build gives it, so that `supports: [Title,
		Editor]` and the capabilities of `auth` resolve as they do in a build.
		The other values are typed as they are written.
	**/
	static function displayedPostTypeOptions(options:Null<Expr>):Array<Null<Expr>> {
		final fields = switch options == null ? null : options.expr {
			case EObjectDecl(fields): fields;
			case EDisplay({expr: EObjectDecl(fields)}, _) | EParenthesis({expr: EObjectDecl(fields)}): fields;
			case _: return [options];
		};
		final values:Array<Null<Expr>> = [];
		for (field in fields) {
			final value = field.expr;
			switch [field.field, value.expr] {
				case ["supports", _]:
					values.push(macro @:pos(value.pos) ($value : Array<wordpresshx.PostTypeSupport>));
				case ["auth", EObjectDecl(capabilities)]:
					for (capability in capabilities) {
						final written = capability.expr;
						values.push(macro @:pos(written.pos) ($written : wordpresshx.WordPress.Capability));
					}
				case _:
					values.push(value);
			}
		}
		return values;
	}

	/** Which rule of a post type class's name `name` breaks (PluginPlanRules.validPostTypeClass). */
	static function postTypeClassRule(name:String):String {
		final digit = ~/[0-9]/;
		if (digit.match(name)) {
			return "has the digit `" + digit.matched(0) + "` in its name";
		}
		if (~/[A-Z][A-Z]/.match(name)) {
			return "has two capitals in a row in its name";
		}
		if (!~/^[A-Z]/.match(name)) {
			return "has a name that starts with `" + PluginError.quote(name.charAt(0)) + "`, not a capital";
		}
		return "has `" + PluginError.quote(~/[A-Za-z]/g.replace(name, "").charAt(0)) + "` in its name";
	}

	/** A post type class name like `name` that keeps the rules, for a fix: the settings field rule's suggestion with its first letter in capitals. */
	static function postTypeClassName(name:String):String {
		final suggestion = upperFirst(settingFieldName(name));
		return PluginPlanRules.validPostTypeClass(suggestion) ? suggestion : "Item";
	}

	/**
		The post type name: the `name` option, a string literal that
		WordPress accepts and does not use itself, or the derived one, which
		must keep the same rules.
	**/
	static function postTypeName(nameExpr:Null<Expr>, subject:String, className:String, pluginSlug:String, position:Position):String {
		final suggestion = shortPostTypeName(pluginSlug, className);
		if (nameExpr == null) {
			final derived = PluginPlanRules.postTypeName(pluginSlug, className);
			if (derived.length > PluginPlanRules.MAX_POST_TYPE) {
				PluginErrors.PostTypeNameTooLong.fail(subject + " gives the post type name `" + derived + "`, which has " + derived.length
					+ " characters; WordPress allows " + PluginPlanRules.MAX_POST_TYPE,
					suggestion, position);
			}
			if (!PluginPlanRules.validPostType(derived)) {
				PluginErrors.InvalidPostTypeName.fail(subject + " gives the post type name `" + derived + "`, which " + postTypeNameRule(derived), suggestion,
					position);
			}
			final reserved = PluginPlanRules.reservedContentName(derived, false);
			if (reserved != null) {
				PluginErrors.ReservedPostTypeName.fail(subject + " gives the post type name `" + derived + "`, " + reserved, suggestion, position);
			}
			return derived;
		}
		final name = switch nameExpr.expr {
			case EConst(CString(value, _)): value;
			case _:
				final problem = "`PostTypes.of` `name` is `" + PluginError.quote(ExprTools.toString(nameExpr)) + "`, not a string literal";
				PluginErrors.NotStringLiteral.fail(problem, "name: \"" + suggestion + "\"", nameExpr.pos);
		};
		if (!PluginPlanRules.validPostType(name)) {
			PluginErrors.InvalidPostTypeName.fail("`PostTypes.of` `name` is `" + PluginError.quote(name) + "`, which " + postTypeNameRule(name), suggestion,
				nameExpr.pos);
		}
		final reserved = PluginPlanRules.reservedContentName(name, false);
		if (reserved != null) {
			PluginErrors.ReservedPostTypeName.fail("`PostTypes.of` `name` is `" + name + "`, " + reserved, suggestion, nameExpr.pos);
		}
		return name;
	}

	/** The URL slugs of the plugin's post types and taxonomies that have pages, with the class of each. */
	static function urlSlugs(postTypes:Array<PluginPostType>, taxonomies:Array<PluginTaxonomy>):Array<{className:String, slug:String}> {
		return [
			for (postType in postTypes)
				if (!postType.hiddenFromVisitors) {className: postType.className, slug: postType.slug}
		].concat([
			for (taxonomy in taxonomies)
				if (!PluginPlanRules.hiddenTaxonomy(taxonomy.postTypes, postTypes)) {className: taxonomy.className, slug: taxonomy.slug}
		]);
	}

	/**
		The URL slug of a post type or taxonomy with pages: the `urlSlug`
		option of `call`, a string literal, or the one that the class gives.
		Neither WordPress nor another type of the plugin (`used`) may have it.
	**/
	static function contentUrlSlug(slugExpr:Null<Expr>, call:String, subject:String, className:String, pluginSlug:String, position:Position,
			used:Array<{className:String, slug:String}>):String {
		final free = (slug:String) -> PluginPlanRules.reservedContentName(slug, true) == null
			&& !Lambda.exists(used, other -> other.slug == slug);
		final prefixed = pluginSlug + "-" + PluginPlanRules.postTypeSlug(className);
		var suggestion = prefixed;
		var number = 2;
		while (!free(suggestion)) {
			suggestion = prefixed + "-" + number++;
		}
		final slug = slugExpr == null ? PluginPlanRules.postTypeSlug(className) : switch slugExpr.expr {
			case EConst(CString(value, _)): value;
			case _:
				final problem = "`" + call + "` `urlSlug` is `" + PluginError.quote(ExprTools.toString(slugExpr)) + "`, not a string literal";
				PluginErrors.NotStringLiteral.fail(problem, "urlSlug: \"" + suggestion + "\"", slugExpr.pos);
		};
		final at = slugExpr == null ? position : slugExpr.pos;
		final source = slugExpr == null ? subject + " gives the URL slug `" : "`" + call + "` `urlSlug` is `";
		if (!PluginPlanRules.validUrlSlug(slug)) {
			final words = [
				for (word in ~/[^a-z0-9]+/g.split(slug.toLowerCase()))
					if (word.length > 0) word
			].join("-");
			PluginErrors.InvalidUrlSlug.fail(source + PluginError.quote(slug) + "`, which " +
				urlSlugRule(slug), PluginPlanRules.validUrlSlug(words) && free(words) ? words : suggestion, at);
		}
		final reserved = PluginPlanRules.reservedContentName(slug, true);
		if (reserved != null) {
			PluginErrors.PostTypeSlugTaken.fail(source + slug + "`, " + reserved, className, suggestion, at);
		}
		for (other in used) {
			if (other.slug == slug) {
				PluginErrors.PostTypeSlugTaken.fail("`" + other.className + "` and `" + className + "` both have the URL slug `" + slug
					+ "`, and WordPress serves one of them at a URL",
					className, suggestion, at);
			}
		}
		return slug;
	}

	/** Which rule of a URL slug `value` breaks (PluginPlanRules.validUrlSlug). */
	static function urlSlugRule(value:String):String {
		if (value.length == 0) {
			return "is empty";
		}
		final other = ~/[^a-z0-9-]/;
		if (other.match(value)) {
			return "has `" + PluginError.quote(other.matched(0)) + "`, and a URL slug has lowercase letters, digits and `-` only";
		}
		return ~/[a-z]/.match(value) ? "has a `-` that does not join two words" : "has no letter, and WordPress uses numbers in URLs for dates and pages";
	}

	/** Which rule of a post type name `value` breaks (PluginPlanRules.validPostType). */
	static function postTypeNameRule(value:String):String {
		if (value.length == 0) {
			return "is empty";
		}
		if (!~/^[a-z]/.match(value)) {
			return "starts with `" + PluginError.quote(value.charAt(0)) + "`, not a lowercase letter";
		}
		final other = ~/[^a-z0-9_]/;
		if (other.match(value)) {
			return "has `" + PluginError.quote(other.matched(0)) + "`, and a post type name has lowercase letters, digits and `_` only";
		}
		return "has " + value.length + " characters; WordPress allows " + PluginPlanRules.MAX_POST_TYPE;
	}

	/**
		A post type name of at most 20 characters for the class `className`
		of the plugin `pluginSlug`, for a fix: the first letter of each word of
		the slug as its prefix, then the class name in snake case, cut to
		fit, such as `rcp_ingredient` for `recipe-cards-pro`.
	**/
	static function shortPostTypeName(pluginSlug:String, className:String, max:Int = PluginPlanRules.MAX_POST_TYPE):String {
		final initials = [for (word in pluginSlug.split("-")) if (word.length > 0) word.charAt(0)].join("");
		final prefix = (~/^[a-z]/.match(initials) ? initials : "p" + initials) + "_";
		final stem = PluginPlanRules.postTypeName("x", className).substr(PluginPlanRules.optionPrefix("x").length);
		var name = prefix + stem;
		if (name.length > max) {
			name = name.substr(0, max);
		}
		while (StringTools.endsWith(name, "_")) {
			name = name.substr(0, name.length - 1);
		}
		final valid = max == PluginPlanRules.MAX_POST_TYPE ? PluginPlanRules.validPostType(name) : PluginPlanRules.validTaxonomy(name);
		return valid
			&& PluginPlanRules.reservedContentName(name, false) == null
			&& PluginPlanRules.reservedRestSaveHook(name, false) == null ? name : prefix + "item";
	}

	/** A post type name for `className` that is not in `taken`, for a fix. */
	static function freePostTypeName(pluginSlug:String, className:String, taken:Array<String>):String {
		final short = shortPostTypeName(pluginSlug, className);
		if (taken.indexOf(short) < 0) {
			return short;
		}
		final numbered = short.substr(0, PluginPlanRules.MAX_POST_TYPE - 2) + "_2";
		return numbered;
	}

	/** A post type's `singular` or `plural`: a string literal of text that WordPress may print as HTML. `fallback` is a text to show in a fix. */
	static function postTypeText(expression:Expr, option:String, fallback:String, call:String = "PostTypes.of"):String {
		final value = switch expression.expr {
			case EConst(CString(value, _)): value;
			case _:
				final problem = "`" + call + "` `" + option + "` is `" + PluginError.quote(ExprTools.toString(expression)) + "`, not a string literal";
				PluginErrors.NotStringLiteral.fail(problem, option + ": \"" + fallback + "\"", expression.pos);
		};
		if (!PluginPlanRules.validDisplayText(value)) {
			PluginErrors.DisplayTextNotPlain.fail("`" + call + "` `" + option + "` `" + PluginError.quote(value) + "` " + displayRule(value),
				plainText(value, fallback), expression.pos);
		}
		return value;
	}

	/** A post type's `hierarchical`, `hasArchive` or `hiddenFromVisitors`: the literal `true` or `false`; false when it is left out. */
	static function postTypeFlag(expression:Null<Expr>, option:String, call:String = "PostTypes.of"):Bool {
		if (expression == null) {
			return false;
		}
		return switch expression.expr {
			case EConst(CIdent("true")): true;
			case EConst(CIdent("false")): false;
			case _:
				PluginErrors.PostTypeFlagNotLiteral.fail("`" + call + "` `" + option + "` is `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not the literal `true` or `false`",
					option, expression.pos);
		};
	}

	/** A post type's `menuIcon`: a string literal that names a Dashicons icon without `dashicons-`; empty when it is left out. */
	static function postTypeIcon(expression:Null<Expr>):String {
		if (expression == null) {
			return "";
		}
		final value = switch expression.expr {
			case EConst(CString(value, _)): value;
			case _:
				final problem = "`PostTypes.of` `menuIcon` is `" + PluginError.quote(ExprTools.toString(expression)) + "`, not a string literal";
				PluginErrors.NotStringLiteral.fail(problem, "menuIcon: \"list-view\"", expression.pos);
		};
		if (!PluginPlanRules.validMenuIcon(value)) {
			final stripped = StringTools.startsWith(value, "dashicons-") ? value.substr("dashicons-".length) : value;
			final words = [
				for (word in ~/[^a-z0-9]+/g.split(stripped.toLowerCase()))
					if (word.length > 0) word
			].join("-");
			PluginErrors.InvalidMenuIcon.fail("`PostTypes.of` `menuIcon` is `"
				+ PluginError.quote(value)
				+ "`, which "
				+ (StringTools.startsWith(value, "dashicons-") ? "starts with `dashicons-`" : "is not lowercase words and digits joined by hyphens"),
				PluginPlanRules.validMenuIcon(words) ? words : "admin-post", expression.pos);
		}
		return value;
	}

	/**
		A post type's `supports`: an array literal of `PostTypeSupport`
		constants, each once, typed where it is written so that `Title` and
		`Editor` name the constants.
	**/
	static function postTypeSupports(expression:Expr):Array<PluginPostTypeSupport> {
		final example = "supports: [Title, Editor]";
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _:
				PluginErrors.SupportsNotListed.fail("`PostTypes.of` `supports` is `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not an array literal", example, expression.pos);
		};
		final supports:Array<PluginPostTypeSupport> = [];
		for (entry in entries) {
			final shown = PluginError.quote(ExprTools.toString(entry));
			final castAt = castPosition(entry);
			// A name that is no constant is reported with the constant it most likely means.
			final typed = castAt == null ?try {
				Context.typeExpr(macro @:pos(entry.pos) ($entry : wordpresshx.PostTypeSupport));
			} catch (error:haxe.macro.Expr.Error) {
				null;
			} : null;
			final value = typed == null ? null : constantString(typed);
			final support = value == null ? null : Lambda.find(PluginPostTypeSupport.ALL, candidate -> (candidate : String) == value);
			if (support == null) {
				switch entry.expr {
					// A name that is no constant is reported with the constant it most likely means.
					case EConst(CIdent(name)) if (castAt == null && SUPPORT_NAMES.indexOf(name) < 0):
						PluginErrors.UnknownSupport.fail("`PostTypes.of` `supports` names `" + name + "`, which is not a `PostTypeSupport` constant", name,
							PluginError.nameChoice(name, SUPPORT_NAMES), entry.pos);
					case _:
						PluginErrors.SupportsNotListed.fail("`PostTypes.of` `supports` entry `" + shown
							+ "` is not a `PostTypeSupport` constant written in place", example,
							castAt == null ? entry.pos : castAt);
				}
			}
			if (supports.indexOf(support) >= 0) {
				PluginErrors.SupportTwice.fail("`PostTypes.of` `supports` lists `" + shown + "` twice", shown, entry.pos);
			}
			supports.push(support);
		}
		return supports;
	}

	/** The names of the `PostTypeSupport` constants, for a fix. */
	static final SUPPORT_NAMES = [
		"Title",
		"Editor",
		"Author",
		"Thumbnail",
		"Excerpt",
		"Comments",
		"Trackbacks",
		"Revisions",
		"PageAttributes",
		"PostFormats",
		"CustomFields"
	];

	/**
		The `auth` object of a post type: one field per post meta field that
		needs a capability besides being allowed to edit the post, named after
		the class's field. `names` are the fields of the class that `owner`
		names.
	**/
	static function authExprs(expression:Null<Expr>, names:Array<String>, owner:String):Map<String, Expr> {
		final result = new Map<String, Expr>();
		if (expression == null) {
			return result;
		}
		final fields = switch expression.expr {
			case EObjectDecl(values): values;
			case _:
				final written = PluginError.quote(ExprTools.toString(expression));
				PluginErrors.AuthNotObject.fail("`auth` is `" + written + "`, not an object literal", "auth: {" + names[0] + ": ManageOptions}",
					expression.pos);
		};
		for (field in fields) {
			if (names.indexOf(field.field) < 0) {
				PluginErrors.UnknownMetaField.fail("`auth` names `" + field.field + "`, which is not a field of `" + owner + "`", field.field,
					PluginError.nameChoice(field.field, names), field.expr.pos);
			}
			if (result.exists(field.field)) {
				PluginErrors.OptionTwice.fail("`auth` sets `" + field.field + "` twice", field.field, field.expr.pos);
			}
			result.set(field.field, field.expr);
		}
		return result;
	}

	/**
		The capability that `auth` gives the post meta field `field`
		(`<class>.<field>`): a `Capability` constant or a `Capability.custom`
		call with a literal name, written in place, that some users have and
		that WordPress checks without an object.
	**/
	static function authCapability(expression:Expr, field:String):String {
		final written = PluginError.quote(ExprTools.toString(expression));
		final example = "auth: {" + field.substr(field.indexOf(".") + 1) + ": ManageOptions}";
		final castAt = castPosition(expression);
		if (castAt != null) {
			PluginErrors.AuthCapabilityNotInPlace.fail("The `auth` capability of `"
				+ field
				+ "`, `"
				+ written
				+ "`, converts a value to `Capability`, which would admit any capability name",
				example, castAt);
		}
		final name = capabilityInPlace(expression, "The `Capability.custom` name of `" + field + "`");
		if (name == null) {
			PluginErrors.AuthCapabilityNotInPlace.fail("The `auth` capability of `"
				+ field
				+ "` is `"
				+ written
				+ "`, not a `Capability` constant or a `Capability.custom` call written in place",
				example, expression.pos);
		}
		final reason = switch RestRules.capabilityRefusal(name) {
			case null: null;
			case EveryUser: "which every user has, so it adds nothing to being allowed to edit the post";
			case NoUser: "which no user has, so nobody could write the value";
			case ObjectCapability | PrimitiveWithoutObject(_) if (~/post|page|block|template/.match(name)):
				"which WordPress checks for one post, and the check here does not name the post";
			case ObjectCapability | PrimitiveWithoutObject(_): "which WordPress checks for one user, comment, term or plugin, and the check here does not name it";
		};
		if (reason != null) {
			PluginErrors.AuthCapabilityRefused.fail("The `auth` capability of `" + field + "` is `" + name + "`, " + reason,
				field.substr(field.indexOf(".") + 1), expression.pos);
		}
		return name;
	}

	/**
		The capability that `expression` writes in place, typed as a
		`Capability`: the name of a `Capability` constant, or of a
		`Capability.custom` call with a literal name that capability names
		allow; null for any other expression. `customSubject` names a custom
		name that is not a string literal, such as "The `Capability.custom`
		name of `Task.estimate`". The caller refuses a type conversion first.
	**/
	static function capabilityInPlace(expression:Expr, customSubject:String):Null<String> {
		final typed = Context.typeExpr({expr: ECheckType(expression, macro :wordpresshx.WordPress.Capability), pos: expression.pos});
		final constant = constantString(typed);
		if (constant != null && capabilityConstants().exists(constant)) {
			return constant;
		}
		return switch unwrap(typed).expr {
			case TCall({expr: TField(_, FStatic(owner, method))}, [custom])
				if (isApiType(owner.get().module, owner.get().name, "Capability_Impl_") && method.get().name == "custom"):
				final literal = constantString(custom);
				if (literal == null) {
					PluginErrors.NotStringLiteral.fail(customSubject + " is not a string literal", "Capability.custom(\"manage_tasks\")", custom.pos);
				}
				if (!RestRules.validCapability(literal)) {
					PluginErrors.InvalidCapabilityName.fail("`Capability.custom` names `" + PluginError.quote(literal) + "`, which " + capabilityRule(literal),
						suggestedCapability(literal),
						expression.pos);
				}
				refuseCustomCapability(literal, expression.pos);
				literal;
			case _: null;
		};
	}

	/** The metadata that a post meta field takes. */
	static final META_METADATA = ["@:label", "@:key"];

	/**
		The post meta of a post type class, in declaration order, without
		their sanitize callbacks and capabilities; each position is the
		field's.
	**/
	static function postMetaFields(owner:ClassType, className:String, pluginSlug:String):Array<Collected<PluginPostMeta>> {
		final fields = owner.fields.get().copy();
		fields.sort((left, right) -> Context.getPosInfos(left.pos).min - Context.getPosInfos(right.pos).min);
		final meta:Array<Collected<PluginPostMeta>> = [];
		for (field in fields) {
			final shownField = PluginError.quote(owner.name + "." + field.name);
			final role = "Post meta field `" + shownField + "`";
			final name = PluginError.quote(field.name);
			for (entry in field.meta.get()) {
				// Haxe itself records a field's initializer as @:value.
				if (entry.name != ":label" && entry.name != ":key" && entry.name != ":value") {
					final metadata = "@" + entry.name;
					PluginErrors.UnknownMetaMetadata.fail(role + " has the metadata `" + metadata + "`, which a post meta field does not take", metadata,
						PluginError.optionChoice(metadata, META_METADATA, owner.name), entry.pos);
				}
			}
			switch field.kind {
				case FMethod(_):
					final problem = "Post type class `" + className + "` has the method `" + field.name + "`, and " + POST_TYPE_CLASS.holds;
					PluginErrors.RecordClassMember.fail(problem, name, field.pos);
				case FVar(AccNormal, AccCtor | AccNever) if (field.isFinal):
				case FVar(_, _):
					PluginErrors.RecordFieldNotPublicFinal.fail(role + " is not `final`", name, field.pos);
			}
			if (!field.isPublic) {
				PluginErrors.RecordFieldNotPublicFinal.fail(role + " is not `public`", name, field.pos);
			}
			final derived = PluginPlanRules.metaKey(pluginSlug, field.name);
			checkSettingFieldName(field, role, "a post meta field name", "the meta key `" + PluginError.quote(derived) + "`");
			final set = ClosedSet.of(field.type);
			final words = set == null ? [] : closedSet(set, role, field.pos);
			final type = set == null ? metaType(field.type, role, name, field.pos) : HookString;
			final example = set != null ? constantExpression(set) : type == HookBool ? "false" : type == HookInt ? "0" : "\"\"";
			final initializer = field.expr();
			if (initializer == null) {
				PluginErrors.RecordFieldWithoutDefault.fail(role + " has no default", "public final " + name + " = " + example + ";", field.pos);
			}
			final kind = switch [unwrap(initializer).expr, type] {
				case [TConst(TString(text)), HookString] if (words.indexOf(text) >= 0): ChoiceMeta(text, words);
				case _ if (set != null):
					final shown = PluginError.quote(TypedExprTools.toString(initializer, true));
					final problem = "The default of post meta field `"
						+ shownField
						+ "` is `"
						+ shown
						+ "`, not a constant of `"
						+ ClosedSet.path(set)
						+ "`";
					PluginErrors.RecordDefaultNotConstant.fail(problem, name, example, initializer.pos);
				case [TConst(TString(text)), HookString] if (!PluginPlanRules.printableAscii(text)):
					final character = firstNonAscii(text);
					final problem = "The default of post meta field `" + shownField + "` has the character `" + character
						+ "`, which WordPressHx does not write into a default yet";
					PluginErrors.SettingDefaultNotAscii.fail(problem, character, name, initializer.pos);
				case [TConst(TString(text)), HookString]: StringMeta(text);
				case [TConst(TBool(value)), HookBool]: BoolMeta(value);
				case [TConst(TInt(value)), HookInt]: IntMeta(value);
				case [TUnop(OpNeg, false, {expr: TConst(TInt(value))}), HookInt]: IntMeta(-value);
				case _:
					final shown = PluginError.quote(TypedExprTools.toString(initializer, true));
					final problem = "The default of post meta field `" + shownField + "` is `" + shown + "`, not a literal or an inline constant";
					PluginErrors.RecordDefaultNotConstant.fail(problem, name, example, initializer.pos);
			};
			final keyText = metaText(field, ":key", role, "@:key(\"" + derived + "\")");
			final key = keyText == null ? derived : keyText;
			final keyPosition = keyText == null ? field.pos : metaPosition(field, ":key");
			final taken = [for (other in meta) other.value.key];
			if (!PluginPlanRules.validMetaKey(key)) {
				final quoted = PluginError.quote(key);
				final stored = keyText == null ? "stores the meta key `" + quoted + "`" : "has `@:key(\"" + quoted + "\")`";
				PluginErrors.InvalidMetaKey.fail(role + " " + stored + ", which " + metaKeyRule(key), name, nearestMetaKey(key, derived, taken), keyPosition);
			}
			if (PluginPlanRules.coreMetaKey(key)) {
				PluginErrors.CoreMetaKey.fail(role + " stores the meta key `" + key + "`, which WordPress itself uses", name, freeMetaKey(derived, taken),
					keyPosition);
			}
			for (existing in meta) {
				if (existing.value.field.toLowerCase() == field.name.toLowerCase()) {
					final problem = "Post meta fields `"
						+ owner.name
						+ "."
						+ existing.value.field
						+ "` and `"
						+ shownField
						+ "` differ only in letter case, and the generated PHP names a method after each, which PHP does not tell apart";
					PluginErrors.MetaFieldCaseTwice.fail(problem, name, PluginError.quote(existing.value.field), field.pos);
				}
				if (existing.value.key == key) {
					final problem = "Post meta fields `" + owner.name + "." + existing.value.field + "` and `" + shownField + "` both store the meta key `"
						+ key + "`; WordPress keeps one value per key and post";
					PluginErrors.MetaKeyTwice.fail(problem, name, freeMetaKey(derived, taken), keyPosition);
				}
			}
			final derivedLabel = PluginPlanRules.settingLabel(field.name);
			final labelText = metaText(field, ":label", role, "@:label(\"" + derivedLabel + "\")");
			final label = labelText == null ? derivedLabel : labelText;
			if (!PluginPlanRules.validDisplayText(label)) {
				final problem = "The label `" + PluginError.quote(label) + "` of post meta field `" + shownField + "` " + displayRule(label);
				PluginErrors.DisplayTextNotPlain.fail(problem, plainText(label, derivedLabel), metaPosition(field, ":label"));
			}
			meta.push({
				value: {
					field: field.name,
					key: key,
					namedKey: keyText != null,
					label: label,
					kind: kind,
					sanitize: null,
					capability: null,
					location: sourceLocation(field.pos)
				},
				position: field.pos
			});
		}
		return meta;
	}

	/** Which rule of a meta key `key` breaks (PluginPlanRules.validMetaKey). */
	static function metaKeyRule(key:String):String {
		if (key.length > PluginPlanRules.MAX_META_KEY) {
			return "has " + key.length + " characters, more than " + PluginPlanRules.MAX_META_KEY;
		}
		final body = StringTools.startsWith(key, "_") ? key.substr(1) : key;
		if (body.length == 0) {
			return "has nothing after `_`";
		}
		if (!~/^[a-z]/.match(body)) {
			return "has `" + PluginError.quote(body.charAt(0)) + "` where a lowercase letter must start it";
		}
		final other = ~/[^a-z0-9_]/;
		return other.match(body) ? "has `" + PluginError.quote(other.matched(0)) + "`, a character that a meta key here does not take" : "is not a meta key";
	}

	/**
		A meta key like `key` that keeps the rules, for a fix: in lowercase,
		with each run of other characters as one `_`, such as `due_date` for
		`due-date`; else `freeMetaKey`.
	**/
	static function nearestMetaKey(key:String, derived:String, taken:Array<String>):String {
		final lead = StringTools.startsWith(key, "_") ? "_" : "";
		final body = ~/_+$/.replace(~/^_+/.replace(~/[^a-z0-9]+/g.replace(key.toLowerCase(), "_"), ""), "");
		final nearest = lead + body;
		return PluginPlanRules.validMetaKey(nearest)
			&& !PluginPlanRules.coreMetaKey(nearest)
			&& taken.indexOf(nearest) < 0 ? nearest : freeMetaKey(derived, taken);
	}

	/** The first of `derived` and numbered keys after it that is not in `taken` and not one that WordPress uses, for a fix. */
	static function freeMetaKey(derived:String, taken:Array<String>):String {
		var candidate = derived;
		var number = 2;
		while (taken.indexOf(candidate) >= 0 || PluginPlanRules.coreMetaKey(candidate) || !PluginPlanRules.validMetaKey(candidate)) {
			candidate = derived + "_" + number;
			number++;
			if (number > 9) {
				return "_my_meta_key";
			}
		}
		return candidate;
	}

	/**
		The words of a closed set (`ClosedSet`) that a post meta field or a
		block attribute holds, in declaration order. Each word is another one, and no conversion
		makes a value that is none of them, so that Haxe code never holds
		one. `role` names the field, at `position`.
	**/
	static function closedSet(set:Ref<AbstractType>, role:String, position:Position):Array<String> {
		requirePublicSet(set, role);
		final path = ClosedSet.path(set);
		final subject = role + " has type `" + path + "`";
		for (conversion in set.get().from) {
			if (conversion.field == null) {
				final from = PluginError.typeText(conversion.t);
				PluginErrors.EnumAbstractFromUnderlying.fail(subject + ", an enum abstract that converts `from " + from
					+ "`, so it can hold a value that is none of its constants", from, path,
					position);
			}
		}
		final constants = ClosedSet.constants(set);
		if (constants.length == 0) {
			PluginErrors.EnumAbstractWithoutConstants.fail(subject + ", an enum abstract without constants", path, position);
		}
		final words:Array<String> = [];
		for (constant in constants) {
			final shown = path + "." + constant.name;
			final word = constant.word;
			if (word == null) {
				PluginErrors.EnumConstantNotLiteral.fail(subject + ", whose constant `" + constant.name + "` has a value that is not a literal", shown,
					constantExample(constant.name), constant.field.pos);
			}
			if (constant.unwritten) {
				PluginErrors.EnumConstantNotLiteral.fail(subject
					+ ", whose constant `"
					+ constant.name
					+ "` has no value, so posts would store its name, and a new name would lose them", shown,
					constantExample(constant.name), constant.field.pos);
			}
			if (!PluginPlanRules.printableAscii(word)) {
				final character = firstNonAscii(word);
				PluginErrors.ClosedSetWordNotAscii.fail("The value of `" + shown + "` has the character `" + character
					+ "`, which a closed set does not hold yet", character, shown,
					constant.field.pos);
			}
			final trimmed = StringTools.trim(word);
			if (trimmed != word) {
				PluginErrors.ClosedSetWordSpace.fail("The value of `"
					+ shown
					+ "` starts or ends with a space, which a form or an import that trims text removes", shown,
					PluginError.quote(trimmed), constant.field.pos);
			}
			final same = [for (known in words) known.toLowerCase()].indexOf(word.toLowerCase());
			if (same >= 0) {
				final other = path + "." + constants[same].name;
				final problem = words[same] == word ? "both have the value `" + PluginError.quote(word) +
					"`, so WordPress stores the same word for both" : "have the values `"
					+ PluginError.quote(words[same])
					+ "` and `"
					+ PluginError.quote(word)
					+ "`, which differ only in letter case, so a plain WordPress query for one finds both";
				PluginErrors.ClosedSetWordTwice.fail("`" + other + "` and `" + shown + "` " + problem, shown, other, constant.field.pos);
			}
			constantLabel(constant, shown);
			words.push(word);
		}
		return words;
	}

	/** The first constant of a closed set as code writes it, such as `Shelf.Fiction`, for a fix. */
	static function constantExpression(set:Ref<AbstractType>):String {
		return set.get().name + "." + ClosedSet.constants(set)[0].name;
	}

	/** The declaration of a constant with its word, for a fix. */
	static function constantExample(name:String, ?word:String):String {
		return "final " + name + " = \"" + (word ?? ClosedSet.wordOf(name)) + "\";";
	}

	/** The closed set to write in place of a Haxe `enum`, with the words of its `@:wpValue`s, for a fix. */
	static function closedSetExample(type:EnumType):String {
		final constants = [
			for (name in type.names)
				constantExample(name, switch type.constructs.get(name)?.meta.extract(":wpValue") {
					case [{params: [{expr: EConst(CString(word))}]}]: word;
					case _: null;
				})
		];
		return "enum abstract " + type.name + "(String) {" + constants.join(" ") + "}";
	}

	/** Reads and writes in other modules convert values to the type, and Haxe finds no `private` type there. */
	static function requirePublicSet(set:Ref<AbstractType>, role:String):Void {
		if (set.get().isPrivate) {
			PluginErrors.CallbackModifier.fail(role + " has the `private` type `" + set.get().name + "`, which reads and writes of the post cannot name",
				"private", set.get().name, set.get().pos);
		}
	}

	/** The text that people read for a constant of a closed set: its `@:label`, or its name in words, such as "Non fiction" for `NonFiction`. */
	static function constantLabel(constant:ClosedSetConstant, shown:String):String {
		final derived = ClosedSet.derivedLabel(constant.name);
		final label = metaText(constant.field, ":label", "The constant `" + shown + "`", "@:label(\"" + derived + "\")") ?? derived;
		if (!PluginPlanRules.validDisplayText(label)) {
			PluginErrors.DisplayTextNotPlain.fail("The label `" + PluginError.quote(label) + "` of `" + shown + "` " + displayRule(label),
				plainText(label, derived), metaPosition(constant.field, ":label"));
		}
		return label;
	}

	/** The types that a post meta value holds. */
	static final META_TYPES = [HookString, HookInt, HookBool];

	/**
		The post meta type of the field that `role` names, whose name `field`
		a fix names. Typedefs are followed one level at a time, so `Null` is
		seen before it is unwrapped.
	**/
	static function metaType(type:Type, role:String, field:String, position:Position):PluginHookValue {
		final choices = listed([for (value in META_TYPES) "`" + value + "`"].concat(["an enum abstract over `String`"]), "or");
		return switch type {
			case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				final set = ClosedSet.of(inner);
				final known = set == null ? knownValueType(inner) : null;
				PluginErrors.RecordFieldType.fail(role + " has type `" + PluginError.typeText(type) + "`, which may be null", field,
					set != null ? "`" + ClosedSet.path(set) + "`" : known == null ? choices : "`" + known + "`", position);
			case TMono(reference):
				final bound = reference.get();
				bound == null ? PluginErrors.RecordFieldType.fail(role + " has a type that Haxe has not inferred yet", field, choices,
					position) : metaType(bound, role, field, position);
			case TEnum(reference, _):
				PluginErrors.RecordFieldType.fail(role
					+ " has type `"
					+ PluginError.typeText(type)
					+ "`, a Haxe `enum`, whose values are objects that post meta cannot hold", field,
					"`"
					+ reference.get().name
					+ "`, declared as `"
					+ closedSetExample(reference.get())
					+ "`", position);
			case TLazy(resolve):
				metaType(resolve(), role, field, position);
			case TType(_, _):
				metaType(Context.follow(type, true), role, field, position);
			case _:
				final known = knownValueType(type);
				if (known == null) {
					final problem = role + " has type `" + PluginError.typeText(type) + "`, which post meta cannot hold here";
					PluginErrors.RecordFieldType.fail(problem, field, choices, position);
				}
				known;
		};
	}

	/** A taxonomy to show in a fix. */
	static inline final TAXONOMY_EXAMPLE = "Taxonomies.of(Topic, {postTypes: [Post]})";

	/** The options of `Taxonomies.of`. */
	static final TAXONOMY_OPTIONS = ["name", "urlSlug", "singular", "plural", "postTypes", "hierarchical"];

	/** How the class checks of `recordClass` name a taxonomy class. */
	static final TAXONOMY_CLASS:RecordClassRole = {
		call: "Taxonomies.of",
		example: "Topic",
		noun: "Taxonomy class",
		builds: "the taxonomy",
		holds: "a taxonomy class has no members yet",
		ownModule: false,
		exampleField: null
	};

	/** Type each listed taxonomy in source order; that order is the order of registration. */
	static function collectTaxonomies(expression:Expr):Array<Collected<PluginTaxonomy>> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _:
				final written = PluginError.quote(ExprTools.toString(expression));
				PluginErrors.ListNotArrayLiteral.fail("`taxonomies` is `" + written + "`, not an array literal", "taxonomies",
					"taxonomies: [" + TAXONOMY_EXAMPLE + "]", expression.pos);
		};
		final taxonomies:Array<Collected<PluginTaxonomy>> = [];
		for (entry in entries) {
			// One report for both refusals: an entry that is not such a call, and one that types without collecting exactly one.
			final before = taxonomies.length;
			if (isCall(entry, "of")) {
				taxonomyCollection = taxonomies;
				final typed = Context.typeExpr(entry);
				taxonomyCollection = null;
				if (taxonomies.length == before + 1 && isMarker(typed, "TaxonomyRegistration")) {
					continue;
				}
			}
			PluginErrors.ListEntryNotDeclaration.fail("`taxonomies` entry `" + PluginError.quote(ExprTools.toString(entry)) +
				"` is not a `Taxonomies.of` call", TAXONOMY_EXAMPLE, entry.pos);
		}
		return taxonomies;
	}

	/**
		One `Taxonomies.of` call: the taxonomy class and the options, each
		checked where it is written. The post types are the plugin's post
		types by class, or `Post` and `Page`.
	**/
	public static function collectTaxonomy(taxonomyExpr:Null<Expr>, options:Null<Expr>):Expr {
		if (isDisplayRequest()) {
			return displayed([taxonomyExpr].concat(displayedTaxonomyOptions(options)), macro wordpresshx.WordPress.TaxonomyRegistration.collected);
		}
		final position = Context.currentPos();
		final taxonomies = taxonomyCollection;
		if (taxonomies == null) {
			PluginErrors.DeclarationOutsideList.fail("`Taxonomies.of` is called outside the `taxonomies` of `WordPress.plugin`, so it adds no taxonomy",
				"Taxonomies.of", "taxonomies", position);
		}
		refuseEmptyCall("Taxonomies.of", [taxonomyExpr, options], TAXONOMY_EXAMPLE);
		final owner = recordClass(taxonomyExpr, TAXONOMY_CLASS);
		final className = owner.pack.concat([owner.name]).join(".");
		final subject = "Taxonomy class `" + className + "`";
		final written = PluginError.quote(ExprTools.toString(taxonomyExpr));
		final pluginSlug = requiredDefine("wordpress-hx-project-id", position);
		for (existing in taxonomies) {
			if (existing.value.className == className) {
				PluginErrors.TaxonomyListedTwice.fail(subject + " is listed twice in `taxonomies`, and each taxonomy class is one taxonomy", written,
					taxonomyExpr.pos);
			}
		}
		final fields = owner.fields.get();
		if (fields.length > 0) {
			PluginErrors.TaxonomyFields.fail(subject
				+ " has the field `"
				+ fields[0].name + "`, which would be term meta, and term meta is not supported yet", className, fields[0].pos);
		}
		if (!PluginPlanRules.validPostTypeClass(owner.name)) {
			PluginErrors.PostTypeClassName.fail(subject
				+ " "
				+ postTypeClassRule(owner.name)
				+ ", and a taxonomy class's name gives its taxonomy name and URL slug", className,
				postTypeClassName(owner.name), owner.pos);
		}
		final values = new Map<String, Expr>();
		if (options != null && !isNullLiteral(options)) {
			switch options.expr {
				case EObjectDecl(entries):
					for (field in entries) {
						if (TAXONOMY_OPTIONS.indexOf(field.field) < 0) {
							PluginErrors.UnknownOption.fail("`Taxonomies.of` has no option `" + field.field + "`", field.field,
								PluginError.optionChoice(field.field, TAXONOMY_OPTIONS, "Taxonomies.of"), field.expr.pos);
						}
						if (values.exists(field.field)) {
							PluginErrors.OptionTwice.fail("`Taxonomies.of` sets `" + field.field + "` twice", field.field, field.expr.pos);
						}
						values.set(field.field, field.expr);
					}
				case _:
					PluginErrors.OptionsNotObject.fail("`Taxonomies.of` options are `" + PluginError.quote(ExprTools.toString(options))
						+ "`, not an object literal",
						"Taxonomies.of(" + written + ", {postTypes: [Post]})", options.pos);
			}
		}
		final name = taxonomyName(values.get("name"), subject, className, pluginSlug, taxonomyExpr.pos);
		final nameExpr = values.get("name");
		final namePosition = nameExpr == null ? taxonomyExpr.pos : nameExpr.pos;
		final taken = [for (other in taxonomies) other.value.name].concat([for (postType in declaredPostTypes) postType.name]);
		for (existing in taxonomies) {
			if (existing.value.name == name) {
				PluginErrors.TaxonomyNameTwice.fail("Taxonomies `" + existing.value.className + "` and `" + className + "` both have the name `" + name
					+ "`, and WordPress keeps one taxonomy per name",
					className, freeTaxonomyName(pluginSlug, className, taken), namePosition);
			}
		}
		for (postType in declaredPostTypes) {
			if (postType.name == name) {
				PluginErrors.TaxonomyNameTwice.fail(subject
					+ " has the name `"
					+ name
					+ "` of the post type `"
					+ postType.className
					+ "`, and WordPress gives each its query variable of that name",
					className, freeTaxonomyName(pluginSlug, className, taken), namePosition);
			}
		}
		final singularExpr = values.get("singular");
		final defaultSingular = PluginPlanRules.postTypeSingular(className);
		final singular = singularExpr == null ? defaultSingular : postTypeText(singularExpr, "singular", defaultSingular, "Taxonomies.of");
		final pluralExpr = values.get("plural");
		final plural = pluralExpr == null ? singular + "s" : postTypeText(pluralExpr, "plural", singular + "s", "Taxonomies.of");
		if (pluralExpr == null && !PluginPlanRules.validDisplayText(plural)) {
			PluginErrors.DisplayTextNotPlain.fail("The plural of the taxonomy `" + name + "`, `" + PluginError.quote(plural) + "`, " + displayRule(plural),
				plainText(plural, "Items"), singularExpr == null ? taxonomyExpr.pos : singularExpr.pos);
		}
		final hierarchical = postTypeFlag(values.get("hierarchical"), "hierarchical", "Taxonomies.of");
		final postTypesExpr = values.get("postTypes");
		final postTypeExample = declaredPostTypes.length > 0 ? simpleName(declaredPostTypes[0].className) : "Post";
		if (postTypesExpr == null) {
			PluginErrors.TaxonomyWithoutPostTypes.fail(subject + " sets no `postTypes`, the post types whose posts its terms belong to", postTypeExample,
				taxonomyExpr.pos);
		}
		final references = switch postTypesExpr.expr {
			case EArrayDecl(values): values;
			case _:
				PluginErrors.TaxonomyPostTypesNotList.fail("`Taxonomies.of` `postTypes` is `" + PluginError.quote(ExprTools.toString(postTypesExpr))
					+ "`, not an array literal", postTypeExample,
					postTypesExpr.pos);
		};
		if (references.length == 0) {
			PluginErrors.TaxonomyWithoutPostTypes.fail("`Taxonomies.of` `postTypes` lists no post type", postTypeExample, postTypesExpr.pos);
		}
		final postTypes:Array<String> = [];
		for (reference in references) {
			final postType = postTypeReference(reference, "`Taxonomies.of` `postTypes` entry", "a taxonomy attaches only to");
			if (postTypes.indexOf(postType) >= 0) {
				PluginErrors.TaxonomyPostTypeTwice.fail("`Taxonomies.of` `postTypes` names the post type `" + postType + "` twice",
					PluginError.quote(ExprTools.toString(reference)), reference.pos);
			}
			postTypes.push(postType);
		}
		final urlSlugExpr = values.get("urlSlug");
		final hidden = PluginPlanRules.hiddenTaxonomy(postTypes, declaredPostTypes);
		final reservedHook = PluginPlanRules.reservedRestSaveHook(name, hidden);
		if (reservedHook != null) {
			PluginErrors.ReservedPostTypeName.fail(subject + " uses the name `" + name + "`, which would reuse the WordPress REST hook `" + reservedHook + "`",
				freeTaxonomyName(pluginSlug, className, taken), namePosition);
		}
		if (hidden && urlSlugExpr != null) {
			PluginErrors.HiddenPostTypeShown.fail("`Taxonomies.of` sets `urlSlug`, but every post type of the taxonomy is `hiddenFromVisitors`, so its terms have no pages",
				"urlSlug",
				urlSlugExpr.pos);
		}
		final slug = hidden ? PluginPlanRules.postTypeSlug(className) : contentUrlSlug(urlSlugExpr, "Taxonomies.of", subject, className, pluginSlug,
			taxonomyExpr.pos, urlSlugs(declaredPostTypes, [for (other in taxonomies) other.value]));
		taxonomies.push({
			value: {
				className: className,
				name: name,
				namedTaxonomy: values.exists("name"),
				slug: slug,
				namedSlug: values.exists("urlSlug"),
				singular: singular,
				plural: plural,
				postTypes: postTypes,
				hierarchical: hierarchical,
				location: sourceLocation(position)
			},
			position: taxonomyExpr.pos
		});
		return macro wordpresshx.WordPress.TaxonomyRegistration.collected;
	}

	/**
		The option values of a `Taxonomies.of` call in a display request, each
		with the type that a build gives it, so that `Post` and `Page` in
		`postTypes` resolve as they do in a build.
	**/
	static function displayedTaxonomyOptions(options:Null<Expr>):Array<Null<Expr>> {
		final fields = switch options == null ? null : options.expr {
			case EObjectDecl(fields): fields;
			case EDisplay({expr: EObjectDecl(fields)}, _) | EParenthesis({expr: EObjectDecl(fields)}): fields;
			case _: return [options];
		};
		final values:Array<Null<Expr>> = [];
		for (field in fields) {
			switch [field.field, field.expr.expr] {
				case ["postTypes", EArrayDecl(references)]:
					for (reference in references) {
						values.push(displayedPostTypeReference(reference));
					}
				case _:
					values.push(field.expr);
			}
		}
		return values;
	}

	/**
		A post type reference in a display request: `Post` and `Page` typed as
		`CorePostType`, as `postTypeReference` types them first, and a class
		as it is written.
	**/
	static function displayedPostTypeReference(reference:Expr):Expr {
		// The request's cursor is an `EDisplay` around the name it is on.
		return switch reference.expr {
			case EConst(CIdent("Post" | "Page")) | EDisplay({expr: EConst(CIdent("Post" | "Page"))}, _):
				macro @:pos(reference.pos) ($reference : wordpresshx.CorePostType);
			case _: reference;
		};
	}

	/**
		The taxonomy name: the `name` option, a string literal that WordPress
		accepts and does not use itself, or the derived one, which must keep
		the same rules.
	**/
	static function taxonomyName(nameExpr:Null<Expr>, subject:String, className:String, pluginSlug:String, position:Position):String {
		final suggestion = shortPostTypeName(pluginSlug, className, PluginPlanRules.MAX_TAXONOMY);
		if (nameExpr == null) {
			final derived = PluginPlanRules.taxonomyName(pluginSlug, className);
			if (derived.length > PluginPlanRules.MAX_TAXONOMY) {
				PluginErrors.TaxonomyNameTooLong.fail(subject + " gives the taxonomy name `" + derived + "`, which has " + derived.length
					+ " characters; WordPress allows " + PluginPlanRules.MAX_TAXONOMY,
					suggestion, position);
			}
			if (!PluginPlanRules.validTaxonomy(derived)) {
				PluginErrors.InvalidTaxonomyName.fail(subject + " gives the taxonomy name `" + derived + "`, which " + taxonomyNameRule(derived), suggestion,
					position);
			}
			final reserved = PluginPlanRules.reservedContentName(derived, false);
			if (reserved != null) {
				PluginErrors.ReservedPostTypeName.fail(subject + " gives the taxonomy name `" + derived + "`, " + reserved, suggestion, position);
			}
			return derived;
		}
		final name = switch nameExpr.expr {
			case EConst(CString(value, _)): value;
			case _:
				final problem = "`Taxonomies.of` `name` is `" + PluginError.quote(ExprTools.toString(nameExpr)) + "`, not a string literal";
				PluginErrors.NotStringLiteral.fail(problem, "name: \"" + suggestion + "\"", nameExpr.pos);
		};
		if (!PluginPlanRules.validTaxonomy(name)) {
			PluginErrors.InvalidTaxonomyName.fail("`Taxonomies.of` `name` is `" + PluginError.quote(name) + "`, which " + taxonomyNameRule(name), suggestion,
				nameExpr.pos);
		}
		final reserved = PluginPlanRules.reservedContentName(name, false);
		if (reserved != null) {
			PluginErrors.ReservedPostTypeName.fail("`Taxonomies.of` `name` is `" + name + "`, " + reserved, suggestion, nameExpr.pos);
		}
		return name;
	}

	/** Which rule of a taxonomy name `value` breaks (PluginPlanRules.validTaxonomy). */
	static function taxonomyNameRule(value:String):String {
		if (value.length == 0) {
			return "is empty";
		}
		if (!~/^[a-z]/.match(value)) {
			return "starts with `" + PluginError.quote(value.charAt(0)) + "`, not a lowercase letter";
		}
		final other = ~/[^a-z0-9_]/;
		if (other.match(value)) {
			return "has `" + PluginError.quote(other.matched(0)) + "`, and a taxonomy name has lowercase letters, digits and `_` only";
		}
		return "has " + value.length + " characters; WordPress allows " + PluginPlanRules.MAX_TAXONOMY;
	}

	/** A taxonomy name for `className` that is not in `taken`, for a fix. */
	static function freeTaxonomyName(pluginSlug:String, className:String, taken:Array<String>):String {
		final short = shortPostTypeName(pluginSlug, className, PluginPlanRules.MAX_TAXONOMY);
		return taken.indexOf(short) < 0 ? short : short.substr(0, PluginPlanRules.MAX_TAXONOMY - 2) + "_2";
	}

	/**
		The post type name that a post type reference names: a post type
		class that `postTypes` of `WordPress.plugin` declares, or `Post` or
		`Page` (`CorePostType`), written directly. `subject` names where it is
		written, such as "`Taxonomies.of` `postTypes` entry", and `accepts`
		what takes it there, such as "a taxonomy attaches only to".
	**/
	static function postTypeReference(expression:Expr, subject:String, accepts:String):String {
		final written = PluginError.quote(ExprTools.toString(expression));
		final declaredExample = declaredPostTypes.length > 0 ? "a post type class, such as `" + simpleName(declaredPostTypes[0].className) + "`" : null;
		final anyReference = declaredExample == null ? "`Post` or `Page`" : declaredExample + ", or `Post` or `Page`";
		final castAt = castPosition(expression);
		if (castAt != null) {
			PluginErrors.PostTypeReferenceForm.fail(subject + " `" + written + "` converts a value, which could name any post type", anyReference, castAt);
		}
		switch unwrapped(expression).expr {
			case EConst(CString(value, _)) if (PluginPlanRules.CORE_POST_TYPE_REFERENCES.indexOf(value) >= 0):
				PluginErrors.PostTypeReferenceForm.fail(subject + " `" + written + "` names core's post type by string", "`" + upperFirst(value) + "`",
					expression.pos);
			case EConst(CString(_, _)):
				PluginErrors.PostTypeReferenceForm.fail(subject + " `" + written + "` names a post type by string; " + accepts
					+ " the plugin's post types, `Post` or `Page`",
					declaredExample == null ? "`Post` or `Page`" : declaredExample, expression.pos);
			case _:
		}
		// `Post` and `Page` first: with `CorePostType` expected, Haxe reads them as its values even where a class of that name is imported.
		// No post type class of the plugin has either name, since its URL slug would be core's post type.
		final asCore = try {
			Context.typeExpr(macro @:pos(expression.pos) ($expression : wordpresshx.CorePostType));
		} catch (error:haxe.macro.Expr.Error) {
			null;
		};
		final core = asCore == null ? null : constantString(asCore);
		if (core != null && PluginPlanRules.CORE_POST_TYPE_REFERENCES.indexOf(core) >= 0) {
			return core;
		}
		final asClass = try {
			Context.typeExpr(expression);
		} catch (error:haxe.macro.Expr.Error) {
			null;
		};
		switch asClass == null ? null : unwrap(asClass).expr {
			case TTypeExpr(TClassDecl(reference)):
				final owner = reference.get();
				final className = owner.pack.concat([owner.name]).join(".");
				final declared = Lambda.find(declaredPostTypes, postType -> postType.className == className);
				if (declared == null) {
					PluginErrors.UnknownPostTypeReference.fail(subject
						+ " `"
						+ written
						+ "` names the class `"
						+ className
						+ "`, which `postTypes` of `WordPress.plugin` does not declare as a post type",
						owner.name, "`Post` or `Page`", expression.pos);
				}
				return declared.name;
			case _:
		}
		return PluginErrors.PostTypeReferenceForm.fail(subject + " `" + written + "` is not a post type class of the plugin, `Post` or `Page`", anyReference,
			expression.pos);
	}

	/**
		`PostTypes.saved(postType)` outside the hook of `Hook.action`, where
		`collectHook` reads it: a hook reference in a display request, and an
		error in a build.
	**/
	public static function postTypeSavedHook(postType:Null<Expr>):Expr {
		return savedHookOutside(postType, "PostTypes.saved", macro(null : wordpresshx.WordPress.ActionHook<(postId:Int, update:Bool) -> Void>));
	}

	/**
		`PostTypes.restSaved(postType)` outside the hook of `Hook.action`: a
		hook reference in a display request, and an error in a build.
	**/
	public static function postTypeRestSavedHook(postType:Null<Expr>):Expr {
		return savedHookOutside(postType, "PostTypes.restSaved", macro(null : wordpresshx.WordPress.ActionHook<(postId:Int, creating:Bool) -> Void>));
	}

	/**
		`PostTypes.afterSave(postType)` outside the hook of `Hook.action`: a
		hook reference in a display request, and an error in a build.
	**/
	public static function postTypeAfterSaveHook(postType:Null<Expr>):Expr {
		return savedHookOutside(postType, "PostTypes.afterSave", macro(null : wordpresshx.WordPress.ActionHook<(postId:Int, update:Bool) -> Void>));
	}

	static function savedHookOutside(postType:Null<Expr>, call:String, placeholder:Expr):Expr {
		if (isDisplayRequest()) {
			return displayed([
				postType == null || isNullLiteral(postType) ? null : displayedPostTypeReference(postType)
			], placeholder);
		}
		return PluginErrors.DeclarationOutsideList.fail("`" + call + "` names a hook only as the hook of a `Hook.action` call", call, "hooks",
			Context.currentPos());
	}

	/**
		The contract of `PostTypes.saved(postType)`,
		`PostTypes.restSaved(postType)` or `PostTypes.afterSave(postType)`
		written as the hook of `Hook.action`, or null for another hook
		expression.

		`PostTypes.saved` is the action `save_post_<name>`, which WordPress
		fires with the post ID, the `WP_Post` and whether the save updated a
		post (`wp_insert_post`); a callback takes the post ID and, optionally,
		that flag, and the adapter leaves out the `WP_Post` between them.

		`PostTypes.restSaved` is the action `rest_after_insert_<name>`, which
		the core REST posts controller fires with the `WP_Post`, the
		`WP_REST_Request` and whether the request created the post, after it
		has written the request's terms and meta; a callback takes the post's
		ID, which the adapter reads from the `WP_Post`, and, optionally, that
		flag.

		`PostTypes.afterSave` is the action `wp_after_insert_post`, which
		WordPress fires for every post type with the post ID, the `WP_Post`,
		whether the save updated a post and the post before the save, after
		the post's terms and meta are written; a callback takes the post ID
		and, optionally, that flag. The registration records the post type,
		and the adapter receives the `WP_Post` to skip a post of another type.
	**/
	static function savedHookContract(expression:Expr):Null<HookContract> {
		final call = switch expression.expr {
			case ECall({expr: EField(owner, field = "saved" | "restSaved" | "afterSave")}, arguments): {owner: owner, field: field, arguments: arguments};
			case _: return null;
		};
		final label = "PostTypes." + call.field;
		final ownerType = try {
			Context.typeExpr(call.owner);
		} catch (error:haxe.macro.Expr.Error) {
			null;
		};
		switch ownerType == null ? null : unwrap(ownerType).expr {
			case TTypeExpr(TClassDecl(reference)) if (isApiType(reference.get().module, reference.get().name, "PostTypes")):
			case _:
				return null;
		}
		if (call.arguments.length > 1) {
			// Haxe refuses the extra argument itself, as for any call of a one-parameter macro.
			return null;
		}
		final arguments = [for (argument in call.arguments) if (!isNullLiteral(argument)) argument];
		if (arguments.length == 0) {
			PluginErrors.DeclarationWithoutArguments.fail("`" + label + "` is called without a post type", label + "(Post)", expression.pos);
		}
		final name = postTypeReference(arguments[0], "`" + label + "` post type", "`" + label + "` takes only");
		// One declaration per post type, however its reference is written: `recordContract` refuses two that differ.
		final declared = Lambda.find(declaredPostTypes, postType -> postType.name == name);
		final reference = declared == null ? upperFirst(name) : simpleName(declared.className);
		final rest = call.field == "restSaved";
		final after = call.field == "afterSave";
		if (rest && declared != null && declared.hiddenFromVisitors) {
			PluginErrors.HiddenPostTypeRestSave.fail("`"
				+ label
				+ "` names the post type `"
				+ name
				+ "`, which is `hiddenFromVisitors` and so not in the REST API: no REST request saves its posts",
				reference, expression.pos);
		}
		return {name: after ? PluginPlanRules.AFTER_SAVE_HOOK : (rest ? PluginPlanRules.REST_SAVED_HOOK_PREFIX : PluginPlanRules.SAVED_HOOK_PREFIX) + name,
			isFilter: false,
			arguments: [
				{
					name: "postId",
					t: Context.getType("Int")
				},
				{name: rest ? "creating" : "update", t: Context.getType("Bool")}
			],
			result: Context.getType("Void"),
			declaration: label
			+ "("
			+ reference
			+ ")",
			layout: after ? PluginPlanRules.AFTER_SAVE_HOOK_ARGUMENTS : rest ? PluginPlanRules.REST_SAVED_HOOK_ARGUMENTS : PluginPlanRules.SAVED_HOOK_ARGUMENTS,
			postType: after ? name : null
		};
	}

	/**
		Warn when a sidebar's `postTypes` names one of the plugin's own post
		types in quotes, which still works: the class would follow a rename
		of the class or of its `name`, and the editor compile reads it. Only
		the server compiles know the plugin's post types; a display request
		reports nothing.
	**/
	static function warnOwnPostTypeByName(name:String, label:String, position:Position):Void {
		if (isEditorCompile() || isDisplayRequest()) {
			return;
		}
		final own = Lambda.find(declaredPostTypes, postType -> postType.name == name);
		if (own != null) {
			PluginErrors.SidebarOwnPostTypeByName.warn("`" + label + "` `postTypes` entry `\"" + PluginError.quote(name) + "\"` names the post type of `"
				+ own.className + "` by its name",
				simpleName(own.className), position);
		}
	}

	/**
		A post type in a sidebar's `postTypes` that is not a name in quotes,
		or the post type of `Editor.metaPanel` (`role`):
		a post type class or `Post` or `Page`, as `postTypeReference` reads it
		in the server compiles. The editor compile collects no post type, so
		it reads the class's simple name and the `postTypes` declarations as
		written (`editorPostTypeNames`); the server compile reads them the
		same way too, and refuses a reference that the editor compile would
		read as another post type, or not at all.
	**/
	static function sidebarPostTypeReference(expression:Expr, label:String, role:String = "`postTypes` entry"):String {
		final subject = "`" + label + "` " + role + " `" + PluginError.quote(ExprTools.toString(expression)) + "`";
		final read = editorPostTypeName(expression);
		if (isEditorCompile()) {
			if (read == null) {
				PluginErrors.PostTypeReferenceForm.fail(subject + " is not a post type class of the plugin, `Post` or `Page`",
					"a post type class of the plugin, `Post` or `Page`", expression.pos);
			}
			return read;
		}
		final name = postTypeReference(expression, "`" + label + "` " + role, label == "Editor.metaPanel" ? "a meta panel takes only" : "a sidebar takes only");
		// The editor script must register the sidebar for the post type that the server compile reads here.
		if (read != name && PluginPlanRules.CORE_POST_TYPE_REFERENCES.indexOf(name) >= 0) {
			// Core's post type through another expression, such as an inline constant.
			PluginErrors.PostTypeReferenceForm.fail(subject
				+ " names core's post type `"
				+ name
				+ "` by an expression that the editor script cannot read",
				"`"
				+ upperFirst(name)
				+ "`", expression.pos);
		}
		if (read != name) {
			final declared = Lambda.find(declaredPostTypes, postType -> postType.name == name);
			final className = declared == null ? name : simpleName(declared.className);
			final writtenName = writtenClassName(expression);
			final writtenText = writtenName == null ? PluginError.quote(ExprTools.toString(expression)) : writtenName;
			// Whether `PostTypes.of` writes the class by its own name, which the editor script reads as this post type.
			final declaredByOwnName = editorPostTypeNames.get(className) == name;
			final separately = ". The editor script is compiled separately and matches class names as you write them, so it ";
			if (writtenText == className) {
				PluginErrors.SidebarPostTypeAlias.fail(subject + " names the class `" + className + "`, which `PostTypes.of` writes by another name"
					+ separately + "does not find `" + className + "`",
					"the other name in `PostTypes.of`", className, expression.pos);
			}
			final replaced = declaredByOwnName ? "`" + writtenText + "`" : editorPostTypeNames.exists(writtenText) ? "`"
				+ writtenText
				+ "` here and in `PostTypes.of`" : "`"
				+ writtenText
				+ "`, and the other name in `PostTypes.of`,";
			PluginErrors.SidebarPostTypeAlias.fail(subject
				+ " is another name for the class `"
				+ className
				+ "`"
				+ separately
				+ (read == null ? "does not find `" + writtenText + "`" : "reads `" + writtenText + "` as the post type `" + read + "`"),
				replaced, className, expression.pos);
		}
		return name;
	}

	/**
		The post type name of a sidebar's post type reference as the editor
		compile reads it, without typing: the simple name of a class, as
		`PostTypes.of` writes it (`editorPostTypeNames`), or `Post` or
		`Page`; null for any other expression.
	**/
	static function editorPostTypeName(expression:Expr):Null<String> {
		final simple = writtenClassName(expression);
		if (simple == null) {
			return null;
		}
		final declared = editorPostTypeNames.get(simple);
		if (declared != null) {
			return declared;
		}
		return switch simple {
			case "Post": "post";
			case "Page": "page";
			case _: null;
		};
	}

	/** The last name of a class or value as written, such as `Task` in `task.board.Task`, inside parentheses or the cursor of a display request too. */
	static function writtenClassName(expression:Expr):Null<String> {
		return switch unwrapped(expression).expr {
			case EConst(CIdent(name)) | EField(_, name): name;
			case _: null;
		};
	}

	/** `expression` without the parentheses and the display request's cursor around it. */
	static function unwrapped(expression:Expr):Expr {
		return switch expression.expr {
			case EParenthesis(inner) | EDisplay(inner, _): unwrapped(inner);
			case _: expression;
		};
	}

	/**
		The name and explicit singular label of each `PostTypes.of` entry, by
		the simple name of its class as written: its `name` literal, or the
		name that its class gives. The editor compile reads the sidebars'
		post types with it, and the server compile refuses a sidebar whose
		post types it would read otherwise.
	**/
	static function readEditorPostTypes(expression:Expr):Void {
		final slug = Context.definedValue("wordpress-hx-project-id");
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: return;
		};
		for (entry in entries) {
			switch unwrapped(entry).expr {
				case ECall({expr: EField(_, "of")}, arguments) if (arguments.length > 0):
					final simple = writtenClassName(arguments[0]);
					if (simple == null) {
						continue;
					}
					var name = slug == null ? null : PluginPlanRules.postTypeName(slug, simple);
					if (arguments.length > 1) {
						switch arguments[1].expr {
							case EObjectDecl(fields):
								for (field in fields) {
									switch [field.field, field.expr.expr] {
										case ["name", EConst(CString(value, _))]: name = value;
										case ["singular", EConst(CString(value, _))]:
											editorPostTypeLabels.push({reference: arguments[0], title: {text: value, position: field.expr.pos}});
										case _:
									}
								}
							case _:
						}
					}
					if (name != null) {
						editorPostTypeNames.set(simple, name);
					}
				case _:
			}
		}
	}

	/** An admin notice to show in a fix. */
	static inline final NOTICE_EXAMPLE = "AdminNotice.of(Sync.missingKey, {type: Warning})";

	/** The options of `AdminNotice.of`. */
	static final NOTICE_OPTIONS = ["type", "dismissible", "capability", "screens"];

	/** The names of the `NoticeType` constants, for a fix. */
	static final NOTICE_TYPE_NAMES = ["Success", "Info", "Warning", "Error"];

	/** Type each listed admin notice in source order; that order is the order in which WordPress shows them. */
	static function collectNotices(expression:Expr):Array<Collected<PluginAdminNotice>> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _:
				final written = PluginError.quote(ExprTools.toString(expression));
				PluginErrors.ListNotArrayLiteral.fail("`notices` is `" + written + "`, not an array literal", "notices", "notices: [" + NOTICE_EXAMPLE + "]",
					expression.pos);
		};
		final notices:Array<Collected<PluginAdminNotice>> = [];
		for (entry in entries) {
			// One report for both refusals: an entry that is not such a call, and one that types without collecting exactly one.
			final before = notices.length;
			if (isCall(entry, "of")) {
				noticeCollection = notices;
				final typed = Context.typeExpr(entry);
				noticeCollection = null;
				if (notices.length == before + 1 && isMarker(typed, "AdminNoticeRegistration")) {
					continue;
				}
			}
			PluginErrors.ListEntryNotDeclaration.fail("`notices` entry `" + PluginError.quote(ExprTools.toString(entry)) + "` is not an `AdminNotice.of` call",
				NOTICE_EXAMPLE, entry.pos);
		}
		return notices;
	}

	/**
		One `AdminNotice.of` call: the message function and the options, each
		checked where it is written. The notice's HTML id and generated
		method come from the function's name (`PluginPlanRules.noticeId`,
		`PhpTargetRules.noticeMethod`), so two notices may not have functions
		of one name.
	**/
	public static function collectNotice(messageExpr:Null<Expr>, options:Null<Expr>):Expr {
		if (isDisplayRequest()) {
			return displayed([messageExpr].concat(displayedNoticeOptions(options)), macro wordpresshx.WordPress.AdminNoticeRegistration.collected);
		}
		final position = Context.currentPos();
		final notices = noticeCollection;
		if (notices == null) {
			PluginErrors.DeclarationOutsideList.fail("`AdminNotice.of` is called outside the `notices` of `WordPress.plugin`, so it adds no notice",
				"AdminNotice.of", "notices", position);
		}
		refuseEmptyCall("AdminNotice.of", [messageExpr, options], NOTICE_EXAMPLE);
		final message = noticeMessage(messageExpr);
		final display = qualified(message);
		final written = PluginError.quote(ExprTools.toString(messageExpr));
		for (existing in notices) {
			if (qualified(existing.value.message) == display) {
				PluginErrors.NoticeListedTwice.fail("The message function `"
					+ display
					+ "` is listed twice in `notices`, and each message function is one notice", written, messageExpr.pos);
			}
		}
		final pluginSlug = requiredDefine("wordpress-hx-project-id", position);
		final id = PluginPlanRules.noticeId(pluginSlug, message.methodName);
		if (!PluginPlanRules.validNoticeId(id)) {
			final problem = "The message function `" + display + "` has no letter or digit in its name, which gives the admin notice its HTML id";
			PluginErrors.NoticeNameless.fail(problem, display, lowerFirst(simpleName(message.className)) + "Notice", messageExpr.pos);
		}
		for (existing in notices) {
			if (PluginPlanRules.noticeId(pluginSlug, existing.value.message.methodName) == id) {
				final other = qualified(existing.value.message);
				final renamed = lowerFirst(simpleName(message.className)) + upperFirst(message.methodName);
				PluginErrors.NoticeIdTwice.fail("The message functions `" + other + "` and `" + display + "` both give their admin notices the HTML id `"
					+ id + "`", display, renamed,
					messageExpr.pos);
			}
		}
		final values = new Map<String, Expr>();
		if (options != null && !isNullLiteral(options)) {
			switch options.expr {
				case EObjectDecl(fields):
					for (field in fields) {
						if (NOTICE_OPTIONS.indexOf(field.field) < 0) {
							PluginErrors.UnknownOption.fail("`AdminNotice.of` has no option `" + field.field + "`", field.field,
								PluginError.optionChoice(field.field, NOTICE_OPTIONS, "AdminNotice.of"), field.expr.pos);
						}
						if (values.exists(field.field)) {
							PluginErrors.OptionTwice.fail("`AdminNotice.of` sets `" + field.field + "` twice", field.field, field.expr.pos);
						}
						values.set(field.field, field.expr);
					}
				case _:
					PluginErrors.OptionsNotObject.fail("`AdminNotice.of` options are `" + PluginError.quote(ExprTools.toString(options))
						+ "`, not an object literal",
						"AdminNotice.of(" + written + ", {type: Warning})", options.pos);
			}
		}
		final typeExpr = values.get("type");
		final dismissibleExpr = values.get("dismissible");
		final capabilityExpr = values.get("capability");
		final screensExpr = values.get("screens");
		notices.push({
			value: {
				message: message,
				type: typeExpr == null ? NoticeInfo : noticeType(typeExpr),
				dismissible: dismissibleExpr == null ? false : noticeFlag(dismissibleExpr),
				capability: capabilityExpr == null ? null : noticeCapability(capabilityExpr),
				screens: screensExpr == null ? [] : noticeScreens(screensExpr),
				location: sourceLocation(position)
			},
			position: messageExpr.pos
		});
		return macro wordpresshx.WordPress.AdminNoticeRegistration.collected;
	}

	/**
		A notice's message function: a public static function that takes only
		settings classes of the plugin and returns the message. In the markup
		package it returns exactly `ServerMarkup`, which the notice prints as
		HTML as it is; elsewhere exactly `String`, which the notice escapes.
		This stock compile sees only the signature of a markup function; the
		reflaxe.php compile of the package checks it again
		(checkMarkupCallbacks), and the private compile checks a text
		function (checkPrivateCallbacks).
	**/
	static function noticeMessage(expression:Expr):PluginHookCallback {
		final role = "`AdminNotice.of` message function";
		final method = staticMethod(expression, role);
		final subject = role + " `" + method.display + "`";
		final markupLane = inMarkupPackage(method.className);
		final pack = markupPackage() ?? defaultMarkupPackage();
		final returned = PluginError.typeText(method.result);
		if (markupLane && !exactly(method.result, isServerMarkup)) {
			PluginErrors.MarkupResultType.fail(subject + " is in the markup package `" + pack + "` but returns `" + returned
				+ "`, and the notice prints its message as HTML as it is",
				method.display, expression.pos);
		}
		if (!markupLane && isServerMarkup(method.result)) {
			PluginErrors.MarkupOutsidePackage.fail(subject + " returns `ServerMarkup`, but is outside the markup package", method.display, pack,
				expression.pos);
		}
		if (!markupLane && !exactly(method.result, isString)) {
			PluginErrors.NoticeTextResult.fail(subject + " returns `" + returned + "`, but a message function outside the markup package returns text",
				method.display, pack, expression.pos);
		}
		for (argument in method.arguments) {
			if (!isObjectType(argument.t)) {
				PluginErrors.TooManyParameters.fail(subject
					+ " takes `"
					+ argument.name
					+ ":"
					+ PluginError.typeText(argument.t)
					+ "`, but the notice passes its message function only settings objects",
					"`"
					+ argument.name
					+ "`", method.display, expression.pos);
			}
		}
		return {
			className: method.className,
			methodName: method.methodName,
			parameters: [],
			settings: settingsParameters(method.arguments, role, method.display, "nothing", expression.pos),
			returnType: markupLane ? HookMarkup : HookString,
			location: method.location
		};
	}

	/**
		A notice's `type`: a `NoticeType` constant, typed where it is written
		so that `Warning` names the constant even where a class of that name
		is imported.
	**/
	static function noticeType(expression:Expr):PluginNoticeType {
		final shown = PluginError.quote(ExprTools.toString(expression));
		final castAt = castPosition(expression);
		final typed = castAt == null ?try {
			Context.typeExpr(macro @:pos(expression.pos) ($expression : wordpresshx.NoticeType));
		} catch (error:haxe.macro.Expr.Error) {
			null;
		} : null;
		final value = typed == null ? null : constantString(typed);
		final type = value == null ? null : Lambda.find(PluginNoticeType.ALL, candidate -> (candidate : String) == value);
		if (type != null) {
			return type;
		}
		return switch expression.expr {
			// A name that is no constant is reported with the constant it most likely means.
			case EConst(CIdent(name)) if (castAt == null && NOTICE_TYPE_NAMES.indexOf(name) < 0):
				PluginErrors.UnknownNoticeType.fail("`AdminNotice.of` `type` names `" + name + "`, which is not a `NoticeType` constant", name,
					PluginError.nameChoice(name, NOTICE_TYPE_NAMES), expression.pos);
			case _:
				final written = switch expression.expr {
					case EConst(CString(text, _)): Lambda.find(NOTICE_TYPE_NAMES, name -> name.toLowerCase() == text);
					case _: null;
				};
				PluginErrors.NoticeTypeNotInPlace.fail("`AdminNotice.of` `type` `" + shown + "` is not a `NoticeType` constant written in the call",
					written ?? "Warning", castAt == null ? expression.pos : castAt);
		};
	}

	/** A notice's `dismissible`: the literal `true` or `false`. */
	static function noticeFlag(expression:Expr):Bool {
		return switch expression.expr {
			case EConst(CIdent("true")): true;
			case EConst(CIdent("false")): false;
			case _:
				PluginErrors.NoticeFlagNotLiteral.fail("`AdminNotice.of` `dismissible` is `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not the literal `true` or `false`",
					expression.pos);
		};
	}

	/**
		A notice's `capability`: a `Capability` constant or a
		`Capability.custom` call with a literal name, written in place, that
		some users have and that WordPress checks without an object.
	**/
	static function noticeCapability(expression:Expr):String {
		final written = PluginError.quote(ExprTools.toString(expression));
		final castAt = castPosition(expression);
		if (castAt != null) {
			PluginErrors.NoticeCapabilityNotInPlace.fail("`AdminNotice.of` `capability` `"
				+ written
				+ "` converts a value to `Capability`, which would admit any capability name", castAt);
		}
		final name = capabilityInPlace(expression, "The `Capability.custom` name of `AdminNotice.of` `capability`");
		if (name == null) {
			PluginErrors.NoticeCapabilityNotInPlace.fail("`AdminNotice.of` `capability` is `"
				+ written
				+ "`, not a `Capability` constant or a `Capability.custom` call written in the call",
				expression.pos);
		}
		final reason = switch RestRules.capabilityRefusal(name) {
			case null: null;
			case EveryUser: "which every user has";
			case NoUser: "which no user has, so nobody would see the notice";
			case ObjectCapability | PrimitiveWithoutObject(_) if (~/post|page|block|template/.match(name)):
				"which is about one post, and a notice names no post";
			case ObjectCapability | PrimitiveWithoutObject(_): "which is about one user, comment, term or plugin, and a notice names none";
		};
		if (reason != null) {
			PluginErrors.NoticeCapabilityRefused.fail("`AdminNotice.of` `capability` is `" + name + "`, " + reason, expression.pos);
		}
		return name;
	}

	/**
		A notice's `screens`: an array literal of `AdminScreen` constants and
		settings classes that `WordPress.plugin` lists, each written directly
		and once; their screen IDs in order.
	**/
	static function noticeScreens(expression:Expr):Array<String> {
		final example = "screens: [Dashboard" + (declaredPages.length > 0 ? ", " + simpleName(declaredPages[0].className) : "") + "]";
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _:
				PluginErrors.ScreensNotListed.fail("`AdminNotice.of` `screens` is `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not an array literal", example, expression.pos);
		};
		if (entries.length == 0) {
			PluginErrors.ScreensEmpty.fail("`AdminNotice.of` `screens` is empty, so the notice would show on no screen", expression.pos);
		}
		final screens:Array<String> = [];
		for (entry in entries) {
			final shown = PluginError.quote(ExprTools.toString(entry));
			final screen = noticeScreen(entry, shown);
			if (screens.indexOf(screen) >= 0) {
				PluginErrors.ScreenTwice.fail("`AdminNotice.of` `screens` names `" + shown + "` twice", shown, entry.pos);
			}
			screens.push(screen);
		}
		return screens;
	}

	/**
		The screen ID that one `screens` entry names: `dashboard` or
		`plugins` for an `AdminScreen` constant, or `settings_page_<slug>`
		for a settings class that `WordPress.plugin` lists.
	**/
	static function noticeScreen(entry:Expr, shown:String):String {
		final choices = ["`Dashboard`", "`Plugins`"].concat([for (page in declaredPages) "`" + simpleName(page.className) + "`"]);
		final choice = listed(choices, "or");
		final castAt = castPosition(entry);
		if (castAt != null) {
			PluginErrors.UnknownScreen.fail("`AdminNotice.of` screen `" + shown + "` converts a value, which could name any screen", shown, choice, castAt);
		}
		switch entry.expr {
			case EConst(CString(value, _)):
				final constant = ["dashboard" => "`Dashboard`", "plugins" => "`Plugins`"].get(value);
				PluginErrors.UnknownScreen.fail("`AdminNotice.of` screen `" + shown + "` names a screen by string", shown, constant ?? choice, entry.pos);
			case _:
		}
		final asCore = try {
			Context.typeExpr(macro @:pos(entry.pos) ($entry : wordpresshx.AdminScreen));
		} catch (error:haxe.macro.Expr.Error) {
			null;
		};
		final core = asCore == null ? null : constantString(asCore);
		final asClass = try {
			Context.typeExpr(entry);
		} catch (error:haxe.macro.Expr.Error) {
			null;
		};
		final listedClass = switch asClass == null ? null : unwrap(asClass).expr {
			case TTypeExpr(TClassDecl(reference)):
				final className = reference.get().pack.concat([reference.get().name]).join(".");
				Lambda.exists(declaredPages, page -> page.className == className) ? className : null;
			case _: null;
		};
		if (core != null && PluginPlanRules.CORE_NOTICE_SCREENS.indexOf(core) >= 0) {
			// With `AdminScreen` expected, Haxe reads `Dashboard` and `Plugins` as its constants even where a class of that
			// name is in scope, so a settings class of that name would silently name WordPress's screen.
			if (listedClass != null) {
				final constant = core == "dashboard" ? "Dashboard" : "Plugins";
				final problem = "`AdminNotice.of` screen `" + shown + "` names both WordPress's screen and the settings class `" + listedClass + "`";
				final either = "`wordpresshx.AdminScreen." + constant + "` or `" + listedClass + "`";
				PluginErrors.ScreenNameAmbiguous.fail(problem, shown, either, entry.pos);
			}
			return core;
		}
		switch asClass == null ? null : unwrap(asClass).expr {
			case TTypeExpr(TClassDecl(reference)):
				final className = reference.get().pack.concat([reference.get().name]).join(".");
				final page = Lambda.find(declaredPages, candidate -> candidate.className == className);
				if (page == null) {
					final problem = "`AdminNotice.of` screen `"
						+ shown
						+ "` names the class `"
						+ className
						+ "`, which `settings` of `WordPress.plugin` does not list as a settings class";
					PluginErrors.ScreenClassNotListed.fail(problem, reference.get().name, entry.pos);
				}
				return PluginPlanRules.settingsScreen(page.slug);
			case _:
		}
		return PluginErrors.UnknownScreen.fail("`AdminNotice.of` screen `" + shown + "` is not `Dashboard`, `Plugins` or a settings class of the plugin",
			shown, choice, entry.pos);
	}

	/**
		The option values of an `AdminNotice.of` call in a display request,
		each with the type that a build gives it, so that `type: Warning`,
		`capability: ManageOptions` and `screens: [Dashboard]` resolve as
		they do in a build. A settings class in `screens` is typed as it is
		written.
	**/
	static function displayedNoticeOptions(options:Null<Expr>):Array<Null<Expr>> {
		final fields = switch options == null ? null : options.expr {
			case EObjectDecl(fields): fields;
			case EDisplay({expr: EObjectDecl(fields)}, _) | EParenthesis({expr: EObjectDecl(fields)}): fields;
			case _: return [options];
		};
		final values:Array<Null<Expr>> = [];
		for (field in fields) {
			final value = field.expr;
			switch [field.field, value.expr] {
				case ["type", _]:
					values.push(macro @:pos(value.pos) ($value : wordpresshx.NoticeType));
				case ["capability", _]:
					values.push(macro @:pos(value.pos) ($value : wordpresshx.WordPress.Capability));
				case ["screens", EArrayDecl(entries)]:
					for (entry in entries) {
						// The request's cursor is an `EDisplay` around the name it is on.
						values.push(switch entry.expr {
							case EConst(CIdent("Dashboard" | "Plugins")) | EDisplay({expr: EConst(CIdent("Dashboard" | "Plugins"))}, _):
								macro @:pos(entry.pos) ($entry : wordpresshx.AdminScreen);
							case _: entry;
						});
					}
				case _:
					values.push(value);
			}
		}
		return values;
	}

	/** A settings page to show in a fix. */
	static inline final SETTINGS_EXAMPLE = "SettingsPage.of(CardSettings)";

	/** The options of `SettingsPage.of`. */
	static final SETTINGS_PAGE_OPTIONS = ["title", "sanitize", "intro", "load"];

	/** Type each listed settings page in source order; that order is the Settings menu order. */
	static function collectSettingsPages(expression:Expr):Array<Collected<PluginSettingsPage>> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _:
				final written = PluginError.quote(ExprTools.toString(expression));
				PluginErrors.ListNotArrayLiteral.fail("`settings` is `" + written + "`, not an array literal", "settings",
					"settings: [" + SETTINGS_EXAMPLE + "]", expression.pos);
		};
		final pages:Array<Collected<PluginSettingsPage>> = [];
		for (entry in entries) {
			// One report for both refusals: an entry that is not such a call, and one that types without collecting exactly one.
			final before = pages.length;
			if (isCall(entry, "of")) {
				settingsPageCollection = pages;
				final typed = Context.typeExpr(entry);
				settingsPageCollection = null;
				if (pages.length == before + 1 && isMarker(typed, "SettingsPageRegistration")) {
					continue;
				}
			}
			PluginErrors.ListEntryNotDeclaration.fail("`settings` entry `" + PluginError.quote(ExprTools.toString(entry)) +
				"` is not a `SettingsPage.of` call", SETTINGS_EXAMPLE, entry.pos);
		}
		return pages;
	}

	public static function collectSettingsPage(settingsExpr:Null<Expr>, options:Null<Expr>):Expr {
		if (isDisplayRequest()) {
			return displayed([settingsExpr, options], macro wordpresshx.WordPress.SettingsPageRegistration.collected);
		}
		final position = Context.currentPos();
		final pages = settingsPageCollection;
		if (pages == null) {
			PluginErrors.DeclarationOutsideList.fail("`SettingsPage.of` is called outside the `settings` of `WordPress.plugin`, so it adds no page",
				"SettingsPage.of", "settings", position);
		}
		refuseEmptyCall("SettingsPage.of", [settingsExpr, options], SETTINGS_EXAMPLE);
		final owner = settingsClass(settingsExpr);
		final className = owner.pack.concat([owner.name]).join(".");
		final subject = "Settings class `" + className + "`";
		// The class as the author wrote it, for a fix.
		final written = PluginError.quote(ExprTools.toString(settingsExpr));
		final pluginSlug = requiredDefine("wordpress-hx-project-id", position);
		for (existing in pages) {
			if (existing.value.className == className) {
				PluginErrors.SettingsClassListedTwice.fail(subject + " is listed twice in `settings`, and each settings class is one page",
					"SettingsPage.of(" + written + ")", settingsExpr.pos);
			}
		}
		final slug = PluginPlanRules.settingsPageSlug(pluginSlug, className, pages.length == 0);
		if (slug == null) {
			final problem = subject + " is not the first settings page, so its page slug is the plugin slug and its name without `Settings`, which is empty";
			PluginErrors.SettingsPageSlugEmpty.fail(problem, className, pluginSlug + "-advanced", settingsExpr.pos);
		}
		if (!PluginPlanRules.validSlug(slug)) {
			PluginErrors.SettingsPageSlugCharacter.fail(subject + " gives the page slug `" + PluginError.quote(slug) + "`, which " + slugRule(slug),
				className, settingsClassName(owner.name, pluginSlug), settingsExpr.pos);
		}
		if (PluginPlanRules.coreSettingsGroups().indexOf(slug) >= 0) {
			final problem = subject
				+ " gives the page slug `"
				+ slug
				+ "`, a settings group of WordPress itself, so saving the page would also save that group";
			PluginErrors.PluginSlugTaken.fail(problem, freeSlug(pluginSlug), settingsExpr.pos);
		}
		for (existing in pages) {
			if (existing.value.slug == slug) {
				// The class's package names it apart from the other class.
				final renamed = (owner.pack.length == 0 ? "Other" : upperFirst(owner.pack[owner.pack.length - 1])) + owner.name;
				final problem = "Settings classes `" + existing.value.className + "` and `" + className + "` both give the page slug `" + slug
					+ "`, and WordPress keeps one page per slug";
				PluginErrors.SettingsPageSlugTwice.fail(problem, className, renamed, settingsExpr.pos);
			}
		}
		// The title a page of this class could have, for a fix.
		final classTitle = PluginPlanRules.settingLabel(owner.name);
		final values = new Map<String, Expr>();
		if (options != null && !isNullLiteral(options)) {
			switch options.expr {
				case EObjectDecl(fields):
					for (field in fields) {
						if (SETTINGS_PAGE_OPTIONS.indexOf(field.field) < 0) {
							PluginErrors.UnknownOption.fail("`SettingsPage.of` has no option `" + field.field + "`", field.field,
								PluginError.optionChoice(field.field, SETTINGS_PAGE_OPTIONS, "SettingsPage.of"), field.expr.pos);
						}
						if (values.exists(field.field)) {
							PluginErrors.OptionTwice.fail("`SettingsPage.of` sets `" + field.field + "` twice", field.field, field.expr.pos);
						}
						values.set(field.field, field.expr);
					}
				case _:
					PluginErrors.OptionsNotObject.fail("`SettingsPage.of` options are `" + PluginError.quote(ExprTools.toString(options))
						+ "`, not an object literal",
						"SettingsPage.of(" + written + ", {title: \"" + classTitle + "\"})", options.pos);
			}
		}
		final collected = settingsFields(owner, className, pluginSlug);
		final sanitizers = sanitizerExprs(values.get("sanitize"), [for (setting in collected) setting.value.field], owner.name);
		final settings:Array<PluginSetting> = [];
		for (entry in collected) {
			final setting = entry.value;
			final sanitizeExpr = sanitizers.get(setting.field);
			settings.push({
				field: setting.field,
				name: setting.name,
				namedOption: setting.namedOption,
				label: setting.label,
				kind: setting.kind,
				sanitize: sanitizeExpr == null ? null : sanitizer(sanitizeExpr, owner.name + "." + setting.field, PluginPlanRules.settingValue(setting.kind)),
				location: setting.location
			});
			for (existing in pages) {
				for (other in existing.value.settings) {
					if (other.name == setting.name) {
						final taken = [for (page in pages) for (stored in page.value.settings) stored.name];
						final prefix = PluginPlanRules.optionPrefix(pluginSlug);
						final stem = PluginPlanRules.settingOptionName(pluginSlug, lowerFirst(settingsStem(owner.name))).substr(prefix.length);
						PluginErrors.SettingsOptionTwice.fail("Settings fields `" + simpleName(existing.value.className) + "." + other.field + "` and `"
							+ owner.name + "." + setting.field + "` both store the option `" + setting.name + "`; WordPress keeps one value per option",
							setting.field, freeOption([
								PluginPlanRules.settingOptionName(pluginSlug, setting.field),
								prefix + stem + "_" + snakeCase(setting.field)
							], prefix, taken), entry.position);
					}
				}
			}
		}
		final titleExpr = values.get("title");
		final title = if (titleExpr != null) {
			pageTitle(titleExpr, classTitle);
		} else if (PluginPlanRules.validDisplayText(pluginName)) {
			pluginName;
		} else {
			PluginErrors.TitleFromPluginName.fail(subject + " has no `title`, and the plugin name `" + PluginError.quote(pluginName)
				+ "`, its title by default, " + displayRule(pluginName),
				written, plainText(pluginName, classTitle), settingsExpr.pos);
		};
		for (existing in pages) {
			if (existing.value.title == title) {
				final other = classTitle == title ? title + " 2" : classTitle;
				final problem = "Settings pages `" + existing.value.className + "` and `" + className + "` both have the title `" + PluginError.quote(title)
					+ "`, so their Settings menu entries would look alike";
				PluginErrors.SettingsTitleTwice.fail(problem, className, other, titleExpr == null ? settingsExpr.pos : titleExpr.pos);
			}
		}
		final introExpr = values.get("intro");
		final loadExpr = values.get("load");
		if (loadExpr != null && introExpr == null) {
			PluginErrors.LoadWithoutIntro.fail("`SettingsPage.of` sets `load` but no `intro`, and only an intro takes what `load` returns", loadExpr.pos);
		}
		final loaded = loadExpr == null ? null : loaderCall(loadExpr, null, "`SettingsPage.of` loader", className);
		final intro = introExpr == null ? null : settingsIntro(introExpr, className, loaded);
		final page:PluginSettingsPage = {
			className: className,
			slug: slug,
			title: title,
			menuTitle: title,
			capability: SettingsCapability.ManageOptions,
			settings: settings,
			intro: intro,
			introLoader: loaded == null || intro == null ? null : loaded.loader(introLoadedName(introExpr)),
			location: sourceLocation(position)
		};
		checkPlannedPage(page, pages.length, position, [for (entry in collected) entry.position], [
			for (setting in settings)
				sanitizers.exists(setting.field) ? sanitizers.get(setting.field).pos : position
		]);
		pages.push({value: page, position: settingsExpr.pos});
		return macro wordpresshx.WordPress.SettingsPageRegistration.collected;
	}

	/**
		A name for the settings class `name` whose page slug keeps the rules,
		for a fix: its letters and digits, with the letter after a removed
		character in capitals, such as `ExtraSettings` for `Extra_Settings`.
	**/
	static function settingsClassName(name:String, pluginSlug:String):String {
		final kept = new StringBuf();
		var capital = false;
		for (index in 0...name.length) {
			final character = name.charAt(index);
			if (~/^[A-Za-z0-9]$/.match(character)) {
				kept.add(capital ? character.toUpperCase() : character);
				capital = false;
			} else {
				capital = true;
			}
		}
		final suggestion = upperFirst(kept.toString());
		final slug = PluginPlanRules.settingsPageSlug(pluginSlug, suggestion, false);
		return slug != null && PluginPlanRules.validSlug(slug) ? suggestion : "AdvancedSettings";
	}

	/**
		A plugin slug like `slug` whose settings page slug and option prefix
		are not names that WordPress uses itself, for a fix.
	**/
	static function freeSlug(slug:String):String {
		for (candidate in [slug + "-plugin", "my-" + slug]) {
			if (PluginPlanRules.coreSettingsGroups().indexOf(candidate) < 0
				&& PluginPlanRules.coreOptionStart(PluginPlanRules.optionPrefix(candidate)) == null) {
				return candidate;
			}
		}
		return "my-plugin";
	}

	/** The first of `candidates` that is an option of the plugin (its prefix is `prefix`), not in `taken`, and not used by WordPress; else the last. */
	static function freeOption(candidates:Array<String>, prefix:String, taken:Array<String>):String {
		for (candidate in candidates) {
			if (PluginPlanRules.validOptionName(candidate, prefix)
				&& taken.indexOf(candidate) < 0
				&& !PluginPlanRules.coreOption(candidate)) {
				return candidate;
			}
		}
		return candidates[candidates.length - 1];
	}

	/** A settings field `name` in snake case, as its option writes it after the plugin's prefix: each capital as `_` and its lowercase letter. */
	static function snakeCase(name:String):String {
		return PluginPlanRules.settingOptionName("x", name).substr(PluginPlanRules.optionPrefix("x").length);
	}

	/** A settings class name without a final `Settings`, as a later page's slug uses it. */
	static function settingsStem(name:String):String {
		return StringTools.endsWith(name, "Settings") ? name.substr(0, name.length - "Settings".length) : name;
	}

	/**
		The plan check that wphx runs on every plugin build: a compile of the
		configured entry point (`wordpress-hx-entry-point`, from
		wordpress-hx.json, never from the plan) with the plan's settings in
		`wordpress-hx-planned-settings`. `WordPress.plugin` compares them as it
		collects each page (checkPlannedPage); this fails the compile when the
		entry point declared no plugin, so the check does not pass without
		comparing. It catches plan drift: a stale, edited, or rewritten plan
		file, or a writer that disagrees with the source. A project macro runs
		arbitrary code in both compiles, so a hostile one could still make them
		agree; the check is not a defense against that.
	**/
	public static function checkPlannedPlugin():Void {
		final entryPoint = Context.definedValue("wordpress-hx-entry-point");
		if (entryPoint == null || Context.definedValue("wordpress-hx-planned-settings") == null) {
			PluginErrors.NotBuiltByWphx.fatal("Haxe was started without the entry point and settings pages that wphx passes to it", Context.currentPos());
		}
		Context.onAfterTyping(types -> {
			if (collected != null) {
				return;
			}
			var position = Context.currentPos();
			for (type in types) {
				switch type {
					case TClassDecl(reference) if (reference.get().pack.concat([reference.get().name]).join(".") == entryPoint):
						position = reference.get().pos;
					case _:
				}
			}
			PluginErrors.EntryPointWithoutPlugin.fail("The entry point `" + entryPoint + "` declares no `WordPress.plugin`", entryPoint, position);
		});
	}

	/**
		The settings pages of the plan that wphx compiles, in the private
		compile only: `wordpress-hx-planned-settings` names the text that
		`PluginPlanCodec.settingsText` wrote from that plan. Elsewhere null.
	**/
	static function plannedSettings(position:Position):Null<Array<SettingsPageLines>> {
		final path = Context.definedValue("wordpress-hx-planned-settings");
		if (path == null) {
			return null;
		}
		final pages = PluginPlanCodec.readSettingsText(File.getContent(path));
		if (pages == null) {
			PluginErrors.WordPressHxDefect.fatal("wphx cannot read the settings pages that it wrote to check `WordPress.plugin`", position);
		}
		return pages;
	}

	/** Words for the keys of the settings text and the parts of a value's shape that a report names. */
	static final FACT_WORDS = [
		"default" => "the default",
		"type" => "the input type",
		"label" => "the label",
		"name" => "the option",
		"namedOption" => "the `@:option` mark",
		"field" => "the field name",
		"title" => "the title",
		"menuTitle" => "the menu title",
		"slug" => "the page slug",
		"capability" => "the capability",
		"className" => "the class",
		"methodName" => "the method",
		"parameter" => "the parameter",
		"parameters" => "the parameters",
		"returnType" => "the return type",
		"settings" => "the settings parameters",
		"intro" => "the intro",
		"introLoader" => "the loader of the intro"
	];

	/**
		The first fact in which `planned` and `declared` differ, two lines of
		the settings text (canonical JSON) or two value shapes such as
		`Array<{id:Int,title:String}>`: the key nearest before the first
		differing character, in words, and the value of that key in each, cut
		as `PluginError.quote` cuts. Without such a key it is the whole value.
	**/
	static function differingPart(planned:String, declared:String):{subject:String, planned:String, declared:String} {
		var index = 0;
		while (index < planned.length && index < declared.length && planned.charAt(index) == declared.charAt(index)) {
			index++;
		}
		final key = ~/"?([A-Za-z]+)"?:$/;
		var start = index;
		while (start > 0) {
			if (key.match(planned.substr(0, start)) && valueEnd(planned, start) >= index) {
				final name = key.matched(1);
				final words = FACT_WORDS.get(name);
				return {
					subject: words == null ? "the field `" + name + "`" : words,
					planned: PluginError.quote(planned.substring(start, valueEnd(planned, start))),
					declared: PluginError.quote(declared.substring(start, valueEnd(declared, start)))
				};
			}
			start--;
		}
		return {subject: "the value", planned: PluginError.quote(planned), declared: PluginError.quote(declared)};
	}

	/** Where the value that starts at `start` in `text` ends: before the `,` or the closing bracket at its own depth, outside strings. */
	static function valueEnd(text:String, start:Int):Int {
		var depth = 0;
		var index = start;
		var inString = false;
		while (index < text.length) {
			final character = text.charAt(index);
			if (inString) {
				if (character == "\\") {
					index++;
				} else if (character == "\"") {
					inString = false;
				}
			} else if (character == "\"") {
				inString = true;
			} else if (character == "{" || character == "[" || character == "<") {
				depth++;
			} else if (character == "}" || character == "]" || character == ">") {
				if (depth == 0) {
					return index;
				}
				depth--;
			} else if (character == "," && depth == 0) {
				return index;
			}
			index++;
		}
		return index;
	}

	/**
		In the private compile, which also types the plugin declaration, check
		that the plan describes this page exactly as the source declares it:
		the page, then each field of its class in order (option, label, kind,
		and default), then each field's sanitize method or its absence. The
		adapter builds the settings object from the plan's fields in order,
		registers the plan's defaults, and calls the plan's sanitize methods,
		so a rewritten plan that swaps fields, changes a default, or drops a
		sanitize method fails here, at the field or the sanitize entry.
	**/
	static function checkPlannedPage(page:PluginSettingsPage, index:Int, position:Position, fieldPositions:Array<Position>,
			sanitizePositions:Array<Position>):Void {
		final planned = plannedSettings(position);
		if (planned == null) {
			return;
		}
		final declared = PluginPlanCodec.settingsLines([page])[0];
		if (index >= planned.length) {
			PluginErrors.PlanDiffers.fail("The plugin plan lists " + count(planned.length, "settings page") + ", but `WordPress.plugin` declares `"
				+ page.className + "` as page " + (index + 1),
				position);
		}
		final expected = planned[index];
		if (expected.page != declared.page) {
			final fact = differingPart(expected.page, declared.page);
			PluginErrors.PlanDiffers.fail("The plugin plan has " + fact.subject + " of settings page `" + page.className + "` as `" + fact.planned
				+ "`, but the source declares `" + fact.declared + "`",
				position);
		}
		final owner = simpleName(page.className);
		for (settingIndex in 0...declared.settings.length) {
			final field = owner + "." + page.settings[settingIndex].field;
			if (settingIndex >= expected.settings.length) {
				PluginErrors.PlanDiffers.fail("The plugin plan lists " + count(expected.settings.length, "setting") + " for `" + page.className
					+ "`, but the class also declares `" + field + "`",
					fieldPositions[settingIndex]);
			}
			final setting = expected.settings[settingIndex];
			if (setting.setting != declared.settings[settingIndex].setting) {
				final fact = differingPart(setting.setting, declared.settings[settingIndex].setting);
				PluginErrors.PlanDiffers.fail("The plugin plan has " + fact.subject + " of `" + field + "` as `" + fact.planned
					+ "`, but the class declares `" + fact.declared + "`",
					fieldPositions[settingIndex]);
			}
			if (setting.sanitize != declared.settings[settingIndex].sanitize) {
				final source = page.settings[settingIndex].sanitize;
				final shown = source == null ? null : source.className + "." + source.methodName;
				final problem = if (setting.sanitize == "null") {
					"The plugin plan has no sanitize method for `" + field + "`, but the source declares `" + shown + "`";
				} else if (shown == null) {
					"The plugin plan has a sanitize method for `" + field + "`, but the source declares none";
				} else {final fact = differingPart(setting.sanitize, declared.settings[settingIndex].sanitize);
					"The plugin plan has "
					+ fact.subject
					+ " of the sanitize method of `"
					+ field
					+ "` as `"
					+ fact.planned
					+ "`, but the source declares `"
					+ fact.declared
					+ "`";
				};
				PluginErrors.PlanDiffers.fail(problem, sanitizePositions[settingIndex]);
			}
		}
		if (expected.settings.length > declared.settings.length) {
			PluginErrors.PlanDiffers.fail("The plugin plan lists " + count(expected.settings.length, "setting") + " for `" + page.className
				+ "`, but the class declares " + count(declared.settings.length, "field"),
				position);
		}
	}

	/**
		The settings class a `SettingsPage.of` call names, after checking that
		it is one: a `final` `@:structInit` class, alone in its module in a
		project source root outside the markup and editor packages, that
		extends and implements nothing and has no type parameters, static
		members, or constructor of its own. The generated adapter builds it
		with the constructor `@:structInit` gives it, and reflaxe.php reads it
		as a record class, so anything else could run code the plan does not
		describe.
	**/
	static function settingsClass(expression:Expr):ClassType {
		return recordClass(expression, SETTINGS_CLASS);
	}

	/** How the class checks of `recordClass` name a settings class. */
	static final SETTINGS_CLASS:RecordClassRole = {
		call: "SettingsPage.of",
		example: "CardSettings",
		noun: "Settings class",
		builds: "the settings",
		holds: "a settings class holds only its settings",
		ownModule: true,
		exampleField: "public final greeting = \"\";"
	};

	/** How the class checks of `recordClass` name a post type class. */
	static final POST_TYPE_CLASS:RecordClassRole = {
		call: "PostTypes.of",
		example: "Task",
		noun: "Post type class",
		builds: "the post meta",
		holds: "a post type class holds only its post meta",
		ownModule: false,
		exampleField: null
	};

	/**
		The class that `expression` names for the declaration `role.call`: a
		`final` `@:structInit` class of the project's source, outside the
		markup and editor packages, without a parent, interfaces, type
		parameters, a constructor of its own, or static members, and with at
		least one field and alone in its module when `role` says so.
	**/
	static function recordClass(expression:Expr, role:RecordClassRole):ClassType {
		final owner = switch unwrap(Context.typeExpr(expression)).expr {
			case TTypeExpr(TClassDecl(reference)): reference.get();
			case _:
				// A class name written in quotes is the one class the author meant.
				final named = switch expression.expr {
					case EConst(CString(name, _)) if (PluginPlanRules.whole(~/[A-Za-z_][A-Za-z0-9_.]*/, name)): name;
					case _: role.example;
				};
				final problem = "`" + role.call + "` is given `" + PluginError.quote(ExprTools.toString(expression)) + "`, not the name of a class";
				PluginErrors.NotAClass.fail(problem, role.call + "(" + PluginError.quote(named) + ")", expression.pos);
		};
		final className = owner.pack.concat([owner.name]).join(".");
		final subject = role.noun + " `" + className + "`";
		final stub = stubModule(owner);
		if (stub != null) {
			// Only the server compiles collect settings pages, so a stand-in class here is one of the editor package.
			final editor = Lambda.find(stubbedPackages, pack -> StringTools.startsWith(stub, pack + ".")) ?? owner.pack.join(".");
			PluginErrors.CallbackInEditorPackage.fail(subject + " is in the editor package `" + editor + "`, which runs in the browser", className, editor,
				expression.pos);
		}
		if (owner.isExtern || owner.isInterface) {
			PluginErrors.RecordClassForm.fail(subject + (owner.isInterface ? " is an interface" : " is an `extern` class"), owner.name, owner.pos);
		}
		if (owner.module != className) {
			PluginErrors.CallbackClassNotMain.fail(subject + " is not the main class of its module `" + owner.module + "`", owner.name, owner.name + ".hx",
				owner.pos);
		}
		if (owner.isPrivate) {
			PluginErrors.CallbackModifier.fail(subject + " is `private`, so the generated PHP cannot build it", "private", className, owner.pos);
		}
		if (owner.meta.has(":native")) {
			PluginErrors.CallbackModifier.fail(subject + " has `@:native`, which renames the PHP class that the generated PHP builds", "@:native", className,
				owner.pos);
		}
		final moduleTypes = Context.getModule(owner.module);
		if (role.ownModule && moduleTypes.length != 1) {
			final other = Lambda.find([for (type in moduleTypes) moduleTypeName(type)], name -> name != owner.name) ?? owner.name;
			PluginErrors.SettingsModuleShared.fail(subject + " shares its module with `" + other + "`", other, other + ".hx", owner.pos);
		}
		requireProjectSource(sourceLocation(owner.pos).path, subject, className, expression.pos);
		final markup = markupPackage();
		if (markup != null && inMarkupPackage(className)) {
			PluginErrors.CallbackInMarkupPackage.fail(subject + " is in the markup package `" + markup + "`, which the plugin's other code cannot use",
				className, markup, owner.pos);
		}
		final local = Context.getLocalClass();
		final editor = local == null ? null : local.get().pack.concat(["editor"]).join(".");
		if (editor != null && StringTools.startsWith(className, editor + ".")) {
			PluginErrors.CallbackInEditorPackage.fail(subject + " is in the editor package `" + editor + "`, which runs in the browser", className, editor,
				owner.pos);
		}
		if (!owner.meta.has(":structInit")) {
			PluginErrors.RecordClassForm.fail(subject + " has no `@:structInit`, which gives it the constructor that builds " + role.builds, owner.name,
				owner.pos);
		}
		if (!owner.isFinal) {
			PluginErrors.RecordClassForm.fail(subject + " is not `final`", owner.name, owner.pos);
		}
		final parent = owner.superClass;
		if (parent != null) {
			final extended = parent.t.get();
			final path = extended.pack.concat([extended.name]).join(".");
			PluginErrors.RecordClassParent.fail(subject + " extends `" + path + "`", "extends " + extended.name, className, owner.pos);
		}
		if (owner.interfaces.length != 0) {
			final implemented = owner.interfaces[0].t.get();
			final path = implemented.pack.concat([implemented.name]).join(".");
			PluginErrors.RecordClassParent.fail(subject + " implements `" + path + "`", "implements " + implemented.name, className, owner.pos);
		}
		if (owner.params.length != 0) {
			final parameters = typeParameters(owner.params);
			PluginErrors.RecordClassParent.fail(subject + " has the type parameters `" + parameters + "`", parameters, className, owner.pos);
		}
		final constructor = owner.constructor;
		if (constructor != null && !constructor.get().meta.has(":compilerGenerated")) {
			PluginErrors.SettingsConstructor.fail(subject + " declares its own constructor, where `@:structInit` gives one that only sets the fields",
				className, constructor.get().pos);
		}
		for (field in owner.statics.get()) {
			PluginErrors.RecordClassMember.fail(subject + " has the static member `" + field.name + "`, and " + role.holds, field.name, field.pos);
		}
		final exampleField = role.exampleField;
		if (exampleField != null && owner.fields.get().length == 0) {
			PluginErrors.RecordClassEmpty.fail(subject + " has no fields", className, exampleField, owner.pos);
		}
		return owner;
	}

	/** The name of a type that a module declares. */
	static function moduleTypeName(type:Type):String {
		return switch type {
			case TInst(reference, _): reference.get().name;
			case TEnum(reference, _): reference.get().name;
			case TType(reference, _): reference.get().name;
			case TAbstract(reference, _): reference.get().name;
			case _: PluginError.typeText(type);
		};
	}

	/** The metadata that a settings field takes. */
	static final SETTING_METADATA = ["@:label", "@:option"];

	/** The settings of a settings class, in declaration order, without their sanitize callbacks; each position is the field's. */
	static function settingsFields(owner:ClassType, className:String, pluginSlug:String):Array<Collected<PluginSetting>> {
		final fields = owner.fields.get().copy();
		fields.sort((left, right) -> Context.getPosInfos(left.pos).min - Context.getPosInfos(right.pos).min);
		final prefix = PluginPlanRules.optionPrefix(pluginSlug);
		final stem = PluginPlanRules.settingOptionName(pluginSlug, lowerFirst(settingsStem(owner.name))).substr(prefix.length);
		final settings:Array<Collected<PluginSetting>> = [];
		for (field in fields) {
			// The field as a report names it, and its name as a fix names it.
			final shownField = PluginError.quote(owner.name + "." + field.name);
			final role = "Settings field `" + shownField + "`";
			final name = PluginError.quote(field.name);
			for (entry in field.meta.get()) {
				// Haxe itself records a field's initializer as @:value.
				if (entry.name != ":label" && entry.name != ":option" && entry.name != ":value") {
					final metadata = "@" + entry.name;
					PluginErrors.UnknownSettingMetadata.fail(role + " has the metadata `" + metadata + "`, which a setting does not take", metadata,
						PluginError.optionChoice(metadata, SETTING_METADATA, owner.name), entry.pos);
				}
			}
			switch field.kind {
				case FMethod(_):
					final problem = "Settings class `" + className + "` has the method `" + field.name + "`, and a settings class holds only its settings";
					PluginErrors.RecordClassMember.fail(problem, name, field.pos);
				case FVar(AccNormal, AccCtor | AccNever) if (field.isFinal):
				case FVar(_, _):
					PluginErrors.RecordFieldNotPublicFinal.fail(role + " is not `final`", name, field.pos);
			}
			if (!field.isPublic) {
				PluginErrors.RecordFieldNotPublicFinal.fail(role + " is not `public`", name, field.pos);
			}
			checkSettingFieldName(field, role, "a settings field name",
				"the option `" + PluginError.quote(PluginPlanRules.settingOptionName(pluginSlug, field.name)) + "`");
			final type = settingType(field.type, role, name, field.pos);
			// A default of the field's type, for a fix.
			final example = type == HookBool ? "false" : "\"\"";
			final initializer = field.expr();
			if (initializer == null) {
				PluginErrors.RecordFieldWithoutDefault.fail(role + " has no default", "public final " + name + " = " + example + ";", field.pos);
			}
			final kind = switch [unwrap(initializer).expr, type] {
				case [TConst(TString(text)), HookString] if (!PluginPlanRules.printableAscii(text)):
					final character = firstNonAscii(text);
					final problem = "The default of settings field `" + shownField + "` has the character `" + character
						+ "`, which WordPressHx does not write into a default yet";
					PluginErrors.SettingDefaultNotAscii.fail(problem, character, name, initializer.pos);
				case [TConst(TString(text)), HookString]: TextSetting(text);
				case [TConst(TBool(checked)), HookBool]: CheckboxSetting(checked);
				case _:
					final written = PluginError.quote(TypedExprTools.toString(initializer, true));
					final problem = "The default of settings field `" + shownField + "` is `" + written + "`, not a literal or an inline constant";
					PluginErrors.RecordDefaultNotConstant.fail(problem, name, example, initializer.pos);
			};
			final derived = PluginPlanRules.settingOptionName(pluginSlug, field.name);
			final optionText = metaText(field, ":option", role, "@:option(\"" + derived + "\")");
			final option = optionText == null ? derived : optionText;
			final optionPosition = optionText == null ? field.pos : metaPosition(field, ":option");
			// The options of the fields before this one.
			final taken = [for (setting in settings) setting.value.name];
			if (!PluginPlanRules.validOptionName(option, prefix)) {
				final quoted = PluginError.quote(option);
				final stored = optionText == null ? "stores the option `" + quoted + "`" : "has `@:option(\"" + quoted + "\")`";
				PluginErrors.SettingOptionName.fail(role + " " + stored + ", which " + optionRule(option, prefix), name,
					suggestedOption(option, prefix, field.name), optionPosition);
			}
			if (PluginPlanRules.coreOption(option)) {
				final reserved = PluginPlanRules.coreOptionStart(prefix);
				if (reserved != null) {
					final problem = role + " stores the option `" + option + "`, and every option of the plugin `" + pluginSlug + "` starts with `"
						+ reserved + "`, a start that WordPress keeps for its own options";
					PluginErrors.PluginSlugTaken.fail(problem, freeSlug(pluginSlug), optionPosition);
				}
				final problem = role + " stores the option `" + option + "`, which WordPress itself uses" + coreOptionUse(option);
				PluginErrors.SettingCoreOption.fail(problem, name, freeOption([derived, derived + "_setting"], prefix, taken), optionPosition);
			}
			for (existing in settings) {
				if (existing.value.name == option) {
					final problem = "Settings fields `" + owner.name + "." + existing.value.field + "` and `" + shownField + "` both store the option `"
						+ option + "`; WordPress keeps one value per option";
					final other = freeOption([derived, prefix + stem + "_" + snakeCase(field.name)], prefix, taken);
					PluginErrors.SettingsOptionTwice.fail(problem, name, other, optionPosition);
				}
			}
			final derivedLabel = PluginPlanRules.settingLabel(field.name);
			final labelText = metaText(field, ":label", role, "@:label(\"" + derivedLabel + "\")");
			final label = labelText == null ? derivedLabel : labelText;
			if (!PluginPlanRules.validDisplayText(label)) {
				final problem = "The label `" + PluginError.quote(label) + "` of settings field `" + shownField + "` " + displayRule(label);
				PluginErrors.DisplayTextNotPlain.fail(problem, plainText(label, derivedLabel), metaPosition(field, ":label"));
			}
			settings.push({
				value: {
					field: field.name,
					name: option,
					namedOption: optionText != null,
					label: label,
					kind: kind,
					sanitize: null,
					location: sourceLocation(field.pos)
				},
				position: field.pos
			});
		}
		return settings;
	}

	/** How WordPress uses its own option `option`, to follow "which WordPress itself uses" in a report. */
	static function coreOptionUse(option:String):String {
		if (!StringTools.endsWith(option, "user_roles")) {
			return ", so saving the page would overwrite it";
		}
		return " for the user roles of a site whose table prefix is `" + option.substr(0, option.length - "user_roles".length) + "`";
	}

	/** Which rule of an option name `name` of the plugin whose option prefix is `prefix` breaks (PluginPlanRules.validOptionName). */
	static function optionRule(name:String, prefix:String):String {
		for (index in 0...name.length) {
			final character = name.charAt(index);
			if (!~/^[a-z0-9_]$/.match(character)) {
				return "has `" + PluginError.quote(character) + "`, which is not a lowercase letter, a digit or `_`";
			}
		}
		if (!StringTools.startsWith(name, prefix)) {
			return "does not start with the plugin's option prefix `" + prefix + "`";
		}
		if (name.length == prefix.length) {
			return "is only the plugin's option prefix";
		}
		if (!~/^[a-z]/.match(name)) {
			return "starts with `" + name.charAt(0) + "`, not a lowercase letter";
		}
		return "has " + name.length + " characters, more than the " + PluginPlanRules.MAX_OPTION_NAME + " that WordPress stores";
	}

	/** The most characters after the plugin's prefix that a suggested option name has. */
	static inline final OPTION_SUGGESTION_LENGTH = 40;

	/**
		An option name for the settings field `field` that keeps the rules,
		for a fix: `written` in lowercase, with each other character as `_`,
		after the plugin's prefix `prefix` unless it starts with it, and at
		most `OPTION_SUGGESTION_LENGTH` characters after the prefix.
	**/
	static function suggestedOption(written:String, prefix:String, field:String):String {
		var rest = ~/[^a-z0-9_]/g.replace(written.toLowerCase(), "_");
		if (StringTools.startsWith(rest, prefix)) {
			rest = rest.substr(prefix.length);
		}
		rest = ~/_+/g.replace(rest, "_");
		if (rest.length > OPTION_SUGGESTION_LENGTH) {
			rest = rest.substr(0, OPTION_SUGGESTION_LENGTH);
		}
		rest = ~/^_+|_+$/g.replace(rest, "");
		return prefix + (rest.length == 0 ? snakeCase(field) : rest);
	}

	/**
		A settings field's option is its name in snake case, each capital
		written as `_` and its lowercase letter, so a name is letters only
		and never has two capitals in a row: otherwise two fields could store
		one option, or the option would not read back as the field.
	**/
	/**
		Refuse a settings or post meta field name that its option or meta key
		would not read back as: `noun` names such a field name, such as "a
		settings field name", and `stored` what the field stores, such as
		"the option `recipe_cards_show_url`".
	**/
	static function checkSettingFieldName(field:ClassField, role:String, noun:String, stored:String):Void {
		final name = field.name;
		if (PluginPlanRules.validSettingField(name)) {
			return;
		}
		final digit = ~/[0-9]/;
		final rule = if (digit.match(name)) {
			"has the digit `" + digit.matched(0) + "`, and " + noun + " has letters only";
		} else if (~/[A-Z][A-Z]/.match(name)) {
			"has two capitals in a row, which would give it " + stored;
		} else if (!~/^[a-z]/.match(name)) {
			"starts with `" + PluginError.quote(name.charAt(0)) + "`, not a lowercase letter";
		} else {
			"has `" + PluginError.quote(~/[A-Za-z]/g.replace(name, "").charAt(0)) + "`, and " + noun + " has letters only";
		};
		PluginErrors.SettingFieldName.fail(role + " " + rule, PluginError.quote(name), settingFieldName(name), field.pos);
	}

	/** The digits as a settings field name spells them. */
	static final DIGIT_WORDS = ["Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"];

	/**
		A settings field name like `name` that keeps the rules, for a fix:
		each digit as a word, each character other than a letter left out,
		with the letter after it in capitals, a run of capitals as one
		capital and lowercase letters (an acronym keeps its first capital,
		and a capital that starts the next word stays: `showURL` gives
		`showUrl`, `HTMLParser` gives `htmlParser`), and the first letter in
		lowercase.
	**/
	static function settingFieldName(name:String):String {
		final words = new StringBuf();
		var capital = false;
		for (index in 0...name.length) {
			final character = name.charAt(index);
			final digit = "0123456789".indexOf(character);
			if (digit >= 0) {
				words.add(DIGIT_WORDS[digit]);
				capital = false;
			} else if (~/^[A-Za-z]$/.match(character)) {
				words.add(capital ? character.toUpperCase() : character);
				capital = false;
			} else {
				capital = true;
			}
		}
		final collapsed = ~/([A-Z])([A-Z]+)(?![a-z])|([A-Z])([A-Z]+)(?=[A-Z][a-z])/g.map(words.toString(), run -> {
			final first = run.matched(1) == null ? run.matched(3) : run.matched(1);
			final rest = run.matched(2) == null ? run.matched(4) : run.matched(2);
			return first + rest.toLowerCase();
		});
		final suggestion = lowerFirst(collapsed);
		return PluginPlanRules.validSettingField(suggestion) ? suggestion : "setting";
	}

	/** The single literal string of a field's `@:label` or `@:option`, or null without one; `example` is one to show in a fix. */
	static function metaText(field:ClassField, name:String, role:String, example:String):Null<String> {
		final entries = field.meta.extract(name);
		if (entries.length == 0) {
			return null;
		}
		final metadata = "@" + name;
		if (entries.length > 1) {
			PluginErrors.SettingMetadataTwice.fail(role + " has `" + metadata + "` twice", metadata, entries[1].pos);
		}
		return switch entries[0].params {
			case [{expr: EConst(CString(value, _))}]: value;
			case params:
				final written = metadata + "(" + [for (param in params) ExprTools.toString(param)].join(", ") + ")";
				PluginErrors.NotStringLiteral.fail(role + " has `" + PluginError.quote(written) + "`, whose value is not one string literal",
					PluginError.quote(example), entries[0].pos);
		};
	}

	static function metaPosition(field:ClassField, name:String):Position {
		final entries = field.meta.extract(name);
		return entries.length == 0 ? field.pos : entries[0].pos;
	}

	/**
		The `sanitize` object of a settings page or a post type: one field per
		value it sanitizes, named after the class's field. `names` are the
		fields of the class that `owner` names.
	**/
	static function sanitizerExprs(expression:Null<Expr>, names:Array<String>, owner:String):Map<String, Expr> {
		final result = new Map<String, Expr>();
		if (expression == null) {
			return result;
		}
		final fields = switch expression.expr {
			case EObjectDecl(values): values;
			case _:
				final written = PluginError.quote(ExprTools.toString(expression));
				// A method that the author named stays the method of the example.
				final method = switch expression.expr {
					case EField(_, _) | EConst(CIdent(_)): written;
					case _: "Sanitizers.clean" + upperFirst(names[0]);
				};
				PluginErrors.SanitizeNotObject.fail("`sanitize` is `" + written + "`, not an object literal", "sanitize: {" + names[0] + ": " + method + "}",
					expression.pos);
		};
		for (field in fields) {
			if (names.indexOf(field.field) < 0) {
				PluginErrors.SanitizeUnknownField.fail("`sanitize` names `" + field.field + "`, which is not a field of `" + owner + "`", field.field,
					PluginError.nameChoice(field.field, names), field.expr.pos);
			}
			if (result.exists(field.field)) {
				PluginErrors.OptionTwice.fail("`sanitize` sets `" + field.field + "` twice", field.field, field.expr.pos);
			}
			result.set(field.field, field.expr);
		}
		return result;
	}

	/**
		The intro of a settings page. The page method passes it the page's
		settings object and prints its result between the heading and the
		form without escaping it again. So it must be server HXX: a function
		of the markup package that returns exactly `ServerMarkup` and takes
		exactly the page's settings class, then the result of the page's
		loader when it has one (`loaded`). This stock compile sees only its
		signature; the reflaxe.php compile of the package checks it again
		(checkMarkupCallbacks).
	**/
	static function settingsIntro(expression:Expr, className:String, loaded:Null<LoadedCall>):PluginHookCallback {
		final method = staticMethod(expression, "`SettingsPage.of` intro");
		final subject = "`SettingsPage.of` intro `" + method.display + "`";
		if (!inMarkupPackage(method.className)) {
			final pack = markupPackage() ?? defaultMarkupPackage();
			PluginErrors.MarkupOutsidePackage.fail(subject + " is outside the markup package `" + pack + "`, whose markup escapes every value it prints",
				method.display, pack, expression.pos);
		}
		if (!exactly(method.result, isServerMarkup)) {
			final problem = subject + " returns `" + PluginError.typeText(method.result) + "`, but the page prints the intro as HTML as it is";
			PluginErrors.MarkupResultType.fail(problem, method.display, expression.pos);
		}
		final arguments = method.arguments;
		final count = loaded == null ? 1 : 2;
		if (arguments.length != count
			|| arguments[0].opt
			|| !exactly(arguments[0].t, type -> classPath(type) == className)
			|| (loaded != null && isObjectType(arguments[1].t))) {
			final actual = "(" + [
				for (argument in arguments)
					(argument.opt ? "?" : "") + argument.name + ":" + PluginError.typeText(argument.t)
			].join(", ") + ")";
			// The author's own parameter names where the intro has them.
			final settingsName = arguments.length > 0 ? arguments[0].name : "settings";
			final dataName = arguments.length > 1 ? arguments[1].name : "data";
			final parameters = "(" + settingsName + ":" + simpleName(className) + (loaded == null ? "" : ", " + dataName + ":" + loaded.shown) + ")";
			final passed = "`" + simpleName(className) + "`" + (loaded == null ? "" : " and then what `" + loaded.display + "` returns");
			PluginErrors.IntroParameters.fail(subject + " takes `" + PluginError.quote(actual) + "`, but the page passes it " + passed, method.display,
				parameters, expression.pos);
		}
		if (loaded != null) {
			takesLoaded(arguments[1], loaded, subject, method.display, expression.pos);
		}
		return {
			className: method.className,
			methodName: method.methodName,
			parameters: [],
			settings: [{name: arguments[0].name, className: className}],
			returnType: HookMarkup,
			location: method.location
		};
	}

	/** The name of an intro's second parameter, which takes its loader's result; settingsIntro checked that it has one. */
	static function introLoadedName(expression:Expr):String {
		return staticMethod(expression, "`SettingsPage.of` intro").arguments[1].name;
	}

	/**
		A sanitize callback has the shape `(value:T) -> T`, with T the type of
		the settings or post meta field `field`: `set` for a field that holds
		a closed set, whose words PHP passes as text (`type`).
	**/
	static function sanitizer(expression:Expr, field:String, type:PluginHookValue, ?set:Ref<AbstractType>):PluginHookCallback {
		final typeName:String = set == null ? type : ClosedSet.path(set);
		final isType = (found:Type, known:Null<PluginHookValue>) -> {
			final other = ClosedSet.of(found);
			set == null ? known == type : other != null && ClosedSet.path(other) == typeName;
		};
		final role = "`" + field + "` sanitize callback";
		final method = staticMethod(expression, role);
		final subject = role + " `" + method.display + "`";
		final markup = markupPackage();
		if (markup != null && inMarkupPackage(method.className)) {
			PluginErrors.CallbackInMarkupPackage.fail(subject + " is in the markup package `" + markup + "`, which only renders HTML", method.display, markup,
				expression.pos);
		}
		if (method.arguments.length == 0) {
			PluginErrors.SanitizeWithoutValue.fail(subject + " takes no parameters, but WordPress passes it the submitted value", "value:" + typeName,
				method.display, expression.pos);
		}
		if (method.arguments.length > 1) {
			final extra = [for (argument in method.arguments.slice(1)) "`" + argument.name + "`"];
			final problem = subject + " takes " + count(method.arguments.length, "parameter") + ", but WordPress passes only the submitted value";
			PluginErrors.TooManyParameters.fail(problem, listed(extra, "and"), method.display, expression.pos);
		}
		final argument = method.arguments[0];
		final parameter = subject + " parameter `" + argument.name + "`";
		if (argument.opt) {
			PluginErrors.OptionalParameter.fail(parameter + " is optional, but WordPress always passes the submitted value", argument.name, expression.pos);
		}
		if (PhpTargetRules.isSuperglobal(argument.name)) {
			PluginErrors.SuperglobalParameter.fail(parameter + " has the name of the PHP superglobal `$" + argument.name
				+ "`, which PHP does not allow as a parameter name", argument.name,
				StringTools.replace(argument.name, "_", "").toLowerCase(), expression.pos);
		}
		final holds = "`" + field + "` holds " + article(typeName) + " `" + typeName + "`";
		if (!isType(argument.t, sanitizeType(argument.t, found -> parameter + " has type `" + found + "`", method.display, expression.pos))) {
			PluginErrors.ParameterTypeDiffers.fail(parameter + " has type `" + PluginError.typeText(argument.t) + "`, but " + holds, argument.name, typeName,
				expression.pos);
		}
		if (!isType(method.result, sanitizeType(method.result, found -> subject + " returns `" + found + "`", method.display, expression.pos))) {
			PluginErrors.SanitizeResultType.fail(subject + " returns `" + PluginError.typeText(method.result) + "`, but " + holds, method.display, typeName,
				expression.pos);
		}
		return {
			className: method.className,
			methodName: method.methodName,
			parameters: [{name: argument.name, type: type}],
			settings: [],
			returnType: type,
			location: method.location
		};
	}

	/**
		The setting type of a sanitize callback's parameter or result, or
		null for another type. `has` gives a report its subject and the type
		it found; a nullable or not yet inferred type fails here.
	**/
	static function sanitizeType(type:Type, has:String->String, callback:String, position:Position):Null<PluginHookValue> {
		return switch type {
			case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				PluginErrors.NullableValue.fail(has(PluginError.typeText(type)) + ", which may be null", PluginError.typeText(type),
					PluginError.typeText(inner), position);
			case TMono(reference):
				final bound = reference.get();
				bound == null ? PluginErrors.TypeNotKnown.fail(noWrittenType(has(PluginError.typeText(type))), callback,
					position) : sanitizeType(bound, has, callback, position);
			case TLazy(resolve):
				sanitizeType(resolve(), has, callback, position);
			case TType(_, _):
				sanitizeType(Context.follow(type, true), has, callback, position);
			case _:
				knownValueType(type);
		};
	}

	/** The types that a setting holds: a text field's `String` and a checkbox's `Bool`. */
	static final SETTING_TYPES = [HookString, HookBool];

	/** The setting type that `type` is, through typedefs, or null; `Null<T>` is not one. */
	static function knownSettingType(type:Type):Null<PluginHookValue> {
		final known = knownValueType(type);
		return SETTING_TYPES.indexOf(known) >= 0 ? known : null;
	}

	/** The `String`, `Int` or `Bool` that `type` is, through typedefs, or null; `Null<T>` is not one. */
	static function knownValueType(type:Type):Null<PluginHookValue> {
		return switch type {
			case TMono(_) | TLazy(_) | TType(_, _):
				final next = Context.follow(type, true);
				next == type ? null : knownValueType(next);
			case TInst(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "String"):
				HookString;
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Int"):
				HookInt;
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Bool"):
				HookBool;
			case _:
				null;
		};
	}

	/**
		The setting type of the settings field that `role` names, whose name
		`field` a fix names. Typedefs are followed one level at a time, so
		`Null` is seen before it is unwrapped.
	**/
	static function settingType(type:Type, role:String, field:String, position:Position):PluginHookValue {
		final choices = listed([for (value in SETTING_TYPES) "`" + value + "`"], "or");
		return switch type {
			case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				final known = knownSettingType(inner);
				PluginErrors.RecordFieldType.fail(role + " has type `" + PluginError.typeText(type) + "`, which may be null", field,
					known == null ? choices : "`" + known + "`", position);
			case TMono(reference):
				final bound = reference.get();
				bound == null ? PluginErrors.RecordFieldType.fail(role + " has a type that Haxe has not inferred yet", field, choices,
					position) : settingType(bound, role, field, position);
			case TLazy(resolve):
				settingType(resolve(), role, field, position);
			case TType(_, _):
				settingType(Context.follow(type, true), role, field, position);
			case _:
				final known = knownSettingType(type);
				if (known == null) {
					final problem = role + " has type `" + PluginError.typeText(type) + "`, which a settings page has no input for";
					PluginErrors.RecordFieldType.fail(problem, field, choices, position);
				}
				known;
		};
	}

	/** The last part of a dotted class path. */
	static function simpleName(className:String):String {
		return className.substr(className.lastIndexOf(".") + 1);
	}

	/** The dotted path of a class instance type, through typedefs and `Null`; null for any other type. */
	static function classPath(type:Type):Null<String> {
		return switch Context.follow(type) {
			case TInst(reference, _): reference.get().pack.concat([reference.get().name]).join(".");
			case _: null;
		};
	}

	/** The path of an abstract without type parameters, such as `wordpress.hx.hxx.BlockContent`; null for any other type. */
	static function abstractPath(type:Type):Null<String> {
		return switch Context.follow(type) {
			case TAbstract(reference, []): reference.get().pack.concat([reference.get().name]).join(".");
			case _: null;
		};
	}

	/** The string of a typed constant, through parentheses, metadata, and an inline constant's wrappers; null otherwise. */
	static function constantString(expression:TypedExpr):Null<String> {
		return switch expression.expr {
			case TConst(TString(value)): value;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null) | TBlock([inner]): constantString(inner);
			case _: null;
		};
	}

	/**
		A settings page's `title`: a string literal of text that WordPress
		may print as HTML (PluginPlanRules.validDisplayText). `fallback` is a
		title to show in a fix.
	**/
	static function pageTitle(expression:Expr, fallback:String):String {
		final value = switch expression.expr {
			case EConst(CString(value, _)): value;
			case _:
				final problem = "The page title is `" + PluginError.quote(ExprTools.toString(expression)) + "`, not a string literal";
				PluginErrors.NotStringLiteral.fail(problem, "title: \"" + fallback + "\"", expression.pos);
		};
		if (!PluginPlanRules.validDisplayText(value)) {
			PluginErrors.DisplayTextNotPlain.fail("The page title `" + PluginError.quote(value) + "` " + displayRule(value), plainText(value, fallback),
				expression.pos);
		}
		return value;
	}

	/** Which rule of the text that WordPress prints as HTML `value` breaks (PluginPlanRules.validDisplayText). */
	static function displayRule(value:String):String {
		if (value.length == 0) {
			return "is empty";
		}
		for (index in 0...value.length) {
			final character = value.charAt(index);
			if (character != " " && !PluginPlanRules.validDisplayText(character)) {
				final code = value.charCodeAt(index);
				final reason = code < 0x20 || code > 0x7e ? "is outside printable ASCII" : "WordPress would print as HTML";
				return "has `" + PluginError.quote(character) + "`, which " + reason;
			}
		}
		if (StringTools.startsWith(value, " ")) {
			return "starts with a space";
		}
		if (StringTools.endsWith(value, " ")) {
			return "ends with a space";
		}
		return "has " + value.length + " characters, more than " + PluginPlanRules.MAX_DISPLAY_TEXT;
	}

	/**
		Text like `value` that WordPress may print as HTML, for a fix: without
		HTML tags, `&` as `and`, each other character outside the alphabet as
		a space, with single spaces and at most `PluginPlanRules.MAX_DISPLAY_TEXT`
		characters; `fallback` when no such text is left.
	**/
	static function plainText(value:String, fallback:String):String {
		final words = StringTools.replace(~/<[^>]*>/g.replace(value, " "), "&", " and ");
		final kept = new StringBuf();
		for (index in 0...words.length) {
			final character = words.charAt(index);
			kept.add(PluginPlanRules.validDisplayText(character) ? character : " ");
		}
		var text = StringTools.trim(~/ +/g.replace(kept.toString(), " "));
		if (text.length > PluginPlanRules.MAX_DISPLAY_TEXT) {
			text = StringTools.trim(text.substr(0, PluginPlanRules.MAX_DISPLAY_TEXT));
		}
		return PluginPlanRules.validDisplayText(text) ? text : fallback;
	}

	static function isCall(expression:Expr, method:String):Bool {
		return switch expression.expr {
			case EParenthesis(inner): isCall(inner, method);
			case ECall({expr: EField(_, name)}, _): name == method;
			case _: false;
		};
	}

	static function isMarker(expression:TypedExpr, owner:String):Bool {
		return switch expression.expr {
			case TParenthesis(inner): isMarker(inner, owner);
			case TField(_, FStatic(reference, field)): isApiType(reference.get().module, reference.get().name, owner) && field.get().name == "collected";
			case _: false;
		};
	}

	/** A registration to show in a fix. */
	static inline final HOOK_EXAMPLE = "Hook.filter(CoreHooks.theTitle, Titles.decorate)";

	static function collectHooks(expression:Expr):Array<Collected<PluginHook>> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _:
				final written = PluginError.quote(ExprTools.toString(expression));
				PluginErrors.ListNotArrayLiteral.fail("`hooks` is `" + written + "`, not an array literal", "hooks", "hooks: [" + HOOK_EXAMPLE + "]",
					expression.pos);
		};
		final hooks:Array<Collected<PluginHook>> = [];
		for (entry in entries) {
			// One report for both refusals: an entry that is not such a call, and one that types without collecting exactly one.
			final before = hooks.length;
			if (isRegistrationCall(entry)) {
				hookCollection = hooks;
				final typed = Context.typeExpr(entry);
				hookCollection = null;
				if (hooks.length == before + 1 && isRegistrationMarker(typed)) {
					continue;
				}
			}
			PluginErrors.ListEntryNotDeclaration.fail("`hooks` entry `" + PluginError.quote(ExprTools.toString(entry))
				+ "` is not a `Hook.action` or `Hook.filter` call", HOOK_EXAMPLE, entry.pos);
		}
		return hooks;
	}

	static function isRegistrationCall(expression:Expr):Bool {
		return switch expression.expr {
			case EParenthesis(inner): isRegistrationCall(inner);
			case ECall({expr: EField(_, "action" | "filter")}, _): true;
			case _: false;
		};
	}

	static function isRegistrationMarker(expression:TypedExpr):Bool {
		return switch expression.expr {
			case TParenthesis(inner): isRegistrationMarker(inner);
			case TField(_, FStatic(owner, field)): isApiType(owner.get().module, owner.get().name, "HookRegistration") && field.get().name == "collected";
			case _: false;
		};
	}

	/**
		One `Hook.action` or `Hook.filter` call. Its arguments are optional in
		the macro's signature only (`refuseEmptyCall`), so that an editor can
		complete the hook while the entry has no callback yet.
	**/
	public static function collectHook(isFilter:Bool, hook:Null<Expr>, callback:Null<Expr>, priority:Null<Expr>):Expr {
		if (isDisplayRequest()) {
			final typedPriority = priority == null
				|| isNullLiteral(priority) ? null : macro @:pos(priority.pos) ($priority : wordpresshx.WordPress.Priority);
			return displayed([hook, callback, typedPriority], macro wordpresshx.WordPress.HookRegistration.collected);
		}
		final label = isFilter ? "Hook.filter" : "Hook.action";
		final position = Context.currentPos();
		final hooks = hookCollection;
		if (hooks == null) {
			PluginErrors.DeclarationOutsideList.fail("`" + label + "` is called outside the `hooks` of `WordPress.plugin`, so it registers nothing", label,
				"hooks", position);
		}
		refuseEmptyCall(label, [hook, callback, priority], label + (isFilter ? "(Hooks.theTitle, Titles.decorate)" : "(Hooks.init, Site.onInit)"));
		if (callback == null || isNullLiteral(callback)) {
			final written = PluginError.quote(ExprTools.toString(hook));
			// The fix keeps a priority that the author wrote.
			final writtenPriority = priority == null
				|| isNullLiteral(priority) ? "" : ", " + PluginError.quote(ExprTools.toString(priority));
			final example = label + "(" + written + ", " + (isFilter ? "Titles.decorate" : "Site.onInit") + writtenPriority + ")";
			PluginErrors.HookWithoutCallback.fail("`" + label + "` registers no callback on `" + written + "`", example, position);
		}
		final contract = hookContract(hook, isFilter, label);
		if (contract.isFilter != isFilter) {
			PluginErrors.HookOtherKind.fail("`" + label + "` registers `" + contract.name + "`, which is " + (contract.isFilter ? "a filter" : "an action"),
				label, contract.isFilter ? "Hook.filter" : "Hook.action", hook.pos);
		}
		final declaration = contract.declaration;
		// PostTypes.afterSave names wp_after_insert_post for one post type: the registration records it, and no contract.
		if (declaration != null && contract.postType == null) {
			recordContract(contract, declaration, hook.pos);
		}
		final resolvedPriority = priority == null || isNullLiteral(priority) ? 10 : constantPriority(priority);
		final registration:PluginHook = {
			kind: isFilter ? Filter : Action,
			hookName: contract.name,
			priority: resolvedPriority,
			callback: staticCallback(callback, contract, label),
			postType: contract.postType
		};
		for (collectedHook in hooks) {
			final existing = collectedHook.value;
			final sameCallback = qualified(existing.callback) == qualified(registration.callback);
			// A callback on PostTypes.afterSave of two post types gets the report of its adapter below, which suggests a second method.
			if (sameCallback
				&& existing.hookName == registration.hookName
				&& existing.priority == registration.priority
				&& existing.postType == registration.postType) {
				PluginErrors.DuplicateRegistration.fail("`" + qualified(registration.callback) + "` is already registered on `" + registration.hookName
					+ "` at priority `" + registration.priority + "`; WordPress keeps one entry per callback and priority",
					qualified(registration.callback), position);
			}
			if (!sameCallback
				&& PhpTargetRules.adapterMethodKey(existing.callback.methodName) == PhpTargetRules.adapterMethodKey(registration.callback.methodName)) {
				refuseSameMethodName("Hook callbacks `" + qualified(existing.callback) + "` and `" + qualified(registration.callback) + "`",
					qualified(existing.callback), qualified(registration.callback), callback.pos);
			}
		}
		final key = adapterArguments(contract, registration.callback.parameters);
		final seen = adapterArgumentsSeen.get(qualified(registration.callback));
		if (seen != null && seen.key != key) {
			refuseArgumentsDiffer(registration.callback, seen.contract, seen.key, contract, key, callback.pos);
		}
		if (seen == null) {
			adapterArgumentsSeen.set(qualified(registration.callback), {key: key, contract: contract});
		}
		hooks.push({value: registration, position: callback.pos});
		return macro wordpresshx.WordPress.HookRegistration.collected;
	}

	/**
		Refuse a lifecycle callback that is also a callback of
		`PostTypes.afterSave` (`WPHX7122`): their one adapter runs the method
		only with the `WP_Post` that `wp_after_insert_post` passes, and
		WordPress passes an activation or deactivation callback only whether
		it is network-wide, and uninstall.php nothing, so it would never run.
	**/
	static function refuseLifecycleAfterSave(options:CollectedOptions, callback:Collected<PluginHookCallback>):Void {
		final hook = Lambda.find(options.hooks, hook -> qualified(hook.value.callback) == qualified(callback.value)
			&& hook.value.postType != null);
		final postType = hook == null ? null : hook.value.postType;
		if (postType == null) {
			return;
		}
		final declaration = afterSaveDeclaration(postType);
		final lifecycle = options.lifecycle;
		final option = lifecycle.activate == callback.value ? "onActivate" : lifecycle.deactivate == callback.value ? "onDeactivate" : "onUninstall";
		final owner = simpleName(callback.value.className);
		final parameters = callback.value.parameters;
		final signature = [for (parameter in parameters) parameter.name + ":" + parameter.type].join(", ");
		final passed = [for (parameter in parameters) parameter.name].join(", ");
		final method = owner + "." + callback.value.methodName;
		final problem = "`"
			+ qualified(callback.value)
			+ "` is the `"
			+ option
			+ "` callback and registered on `"
			+ declaration
			+ "`; the generated plugin calls each method in one way, and on `PostTypes.afterSave` it runs the method only with the post that `"
			+ PluginPlanRules.AFTER_SAVE_HOOK
			+ "` passes";
		PluginErrors.CallbackArgumentsDiffer.fail(problem, declaration,
			"`" + method + "AfterSave(" + signature + ")`, that calls `" + method + "(" + passed + ")`", callback.position);
	}

	/**
		A hook as a report names it: its declaration, such as
		`PostTypes.saved(Task)`, a generated core contract as an author writes
		it, `CoreHooks.<field>`, or the name of a reviewed hook.
	**/
	static function shownHook(contract:HookContract):String {
		final declaration = contract.declaration;
		if (declaration == null) {
			return contract.name;
		}
		return StringTools.startsWith(declaration, "wordpresshx.CoreHooks.") ? declaration.substr("wordpresshx.".length) : declaration;
	}

	/** `PostTypes.afterSave(<reference>)` for a post type name, as a report shows it: the class of a plugin post type, or `Post` or `Page`. */
	static function afterSaveDeclaration(postType:String):String {
		final declared = Lambda.find(declaredPostTypes, declared -> declared.name == postType);
		return "PostTypes.afterSave(" + (declared == null ? upperFirst(postType) : simpleName(declared.className)) + ")";
	}

	/**
		The error for a callback registered on a hook that passes its
		parameters from other places than its first hook does, or on
		`PostTypes.afterSave` with another hook or post type (`WPHX7122`),
		with a second method to register in its place: it takes the
		parameters that the second hook passes and calls the callback, with
		the flag inverted between `update` (`PostTypes.saved`,
		`PostTypes.afterSave`) and `PostTypes.restSaved`'s `creating`.
	**/
	static function refuseArgumentsDiffer(callback:PluginHookCallback, first:HookContract, firstKey:String, second:HookContract, secondKey:String,
			position:Position):Void {
		final shown = shownHook;
		final postId = (key:String) -> StringTools.contains(key, "WP_Post");
		final forms = if (postId(firstKey) != postId(secondKey)) {
			", which pass the post in different forms (" + (postId(firstKey) ? "a `WP_Post`, an ID" : "an ID, a `WP_Post`") + ")";
		} else if (first.postType != second.postType) {
			"; the generated plugin calls each method in one way, and on `PostTypes.afterSave` it runs the method only for posts of one type";
		} else {
			", which pass its parameters from different places (" + firstKey + "; " + secondKey + ")";
		};
		final taken = callback.parameters.length;
		final owner = simpleName(callback.className);
		final secondType = second.postType;
		// On PostTypes.afterSave of a second post type, the method is named after the type, as `Post` in `PostTypes.afterSave(Post)`.
		final suffix = if (second.layout == PluginPlanRules.REST_SAVED_HOOK_ARGUMENTS) {
			"AfterRest";
		} else if (second.layout == PluginPlanRules.SAVED_HOOK_ARGUMENTS) {
			"Saved";
		} else if (secondType != null && first.postType != null) {
			final declaration = afterSaveDeclaration(secondType);
			"For" + declaration.substring("PostTypes.afterSave(".length, declaration.length - 1);
		} else if (secondType != null) {
			"AfterSave";
		} else {
			"Again";
		};
		// The flags of PostTypes.saved and PostTypes.afterSave are `update`, and PostTypes.restSaved's is `creating`, its opposite.
		final inverted = first.layout != null && second.layout != null && taken > 1 && first.arguments[1].name != second.arguments[1].name;
		final signature = [
			for (index in 0...taken)
				second.arguments[index].name + ":" + PluginError.typeText(second.arguments[index].t)
		].join(", ");
		final passed = [
			for (index in 0...taken)
				(inverted && index == 1 ? "!" : "") + second.arguments[index].name
		].join(", ");
		final registered = "`" + qualified(callback) + "` is registered on `" + shown(first) + "` and `" + shown(second) + "`";
		final method = "`" + owner + "." + callback.methodName + suffix + "(" + signature + ")`";
		PluginErrors.CallbackArgumentsDiffer.fail(registered + forms, shown(second),
			method + ", that calls `" + owner + "." + callback.methodName + "(" + passed + ")`", position);
	}

	/**
		Where a hook passes a callback's parameters, as a report shows it,
		such as `postId as argument 1, update as argument 3`: the place of
		each, from 1, and whether the parameter is the ID of the `WP_Post`
		there; for `PostTypes.afterSave`, also the post type whose posts alone
		the adapter passes on. A hook passes most callbacks their parameters
		as its first arguments; `PostTypes.saved`, `PostTypes.restSaved` and
		`PostTypes.afterSave` pass them around arguments that no callback
		takes.
	**/
	static function adapterArguments(contract:HookContract, parameters:Array<PluginHookParameter>):String {
		final layout = contract.layout;
		if (layout == null) {
			return [
				for (index => parameter in parameters)
					parameter.name + " as argument " + (index + 1)
			].join(", ");
		}
		final taken = PluginPlanRules.takenArguments(layout, parameters.length);
		final places = [
			for (index => position in taken)
				parameters[index].name + (layout[position].type == ContractPostId ? " as the ID of the WP_Post in argument " : " as argument ") + (position + 1)
		].join(", ");
		final postType = contract.postType;
		return postType == null ? places : places + " for posts of " + postType;
	}

	/** A route to show in a fix. */
	static inline final ROUTE_EXAMPLE = "Rest.get(\"/todos/{id}\", UserCan(EditPosts), Todos.show)";

	/** The calls that declare a route, as reports list them. */
	static inline final ROUTE_CALLS = "`Rest.get`, `Rest.post`, `Rest.put`, `Rest.patch` or `Rest.delete`";

	/** The handler parameter that takes the JSON body of a route that is not `GET`. */
	static inline final BODY_PARAMETER = "body";

	/** The handler parameter that takes the query values of a route, of any method. */
	static inline final QUERY_PARAMETER = "query";

	/** A path to show in a fix, with a value of each kind. */
	static inline final PATH_EXAMPLE = "/todos/{id}/{slug:[a-z-]+}";

	/** Type each listed route in source order; that order is the native registration order. */
	static function collectRoutes(expression:Expr):Array<Collected<PluginRoute>> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _:
				final written = PluginError.quote(ExprTools.toString(expression));
				PluginErrors.ListNotArrayLiteral.fail("`routes` is `" + written + "`, not an array literal", "routes", "routes: [" + ROUTE_EXAMPLE + "]",
					expression.pos);
		};
		final routes:Array<Collected<PluginRoute>> = [];
		for (entry in entries) {
			// One report for both refusals: an entry that is not such a call, and one that types without collecting exactly one.
			final before = routes.length;
			if (isRouteCall(entry)) {
				routeCollection = routes;
				final typed = Context.typeExpr(entry);
				routeCollection = null;
				if (routes.length == before + 1 && isRouteMarker(typed)) {
					continue;
				}
			}
			PluginErrors.ListEntryNotDeclaration.fail("`routes` entry `" + PluginError.quote(ExprTools.toString(entry)) + "` is not a call of " + ROUTE_CALLS,
				ROUTE_EXAMPLE, entry.pos);
		}
		return routes;
	}

	static function isRouteCall(expression:Expr):Bool {
		return switch expression.expr {
			case EParenthesis(inner): isRouteCall(inner);
			case ECall({expr: EField(_, "get" | "post" | "put" | "patch" | "delete")}, _): true;
			case _: false;
		};
	}

	static function isRouteMarker(expression:TypedExpr):Bool {
		return switch expression.expr {
			case TParenthesis(inner): isRouteMarker(inner);
			case TField(_, FStatic(owner, field)): isApiType(owner.get().module, owner.get().name, "RestRoute") && field.get().name == "collected";
			case _: false;
		};
	}

	public static function collectRoute(method:PluginRouteMethod, pathExpr:Null<Expr>, permissionExpr:Null<Expr>, handlerExpr:Null<Expr>,
			optionsExpr:Null<Expr>):Expr {
		if (isDisplayRequest()) {
			final permission = permissionExpr == null
				|| isNullLiteral(permissionExpr) ? null : macro @:pos(permissionExpr.pos) ($permissionExpr : wordpresshx.WordPress.Permission);
			final options = optionsExpr == null
				|| isNullLiteral(optionsExpr) ? null : macro @:pos(optionsExpr.pos) ($optionsExpr : wordpresshx.WordPress.RouteOptions);
			return displayed([pathExpr, permission, handlerExpr, options], macro wordpresshx.WordPress.RestRoute.collected);
		}
		final label = "Rest." + (method : String).toLowerCase();
		final position = Context.currentPos();
		final routes = routeCollection;
		if (routes == null) {
			if (isEditorCompile()) {
				PluginErrors.RouteInBrowserCode.fail("`" + label + "` declares a route, but this code runs in the browser", position);
			}
			PluginErrors.DeclarationOutsideList.fail("`" + label + "` is called outside the `routes` of `WordPress.plugin`, so it registers no route", label,
				"routes", position);
		}
		refuseEmptyCall(label, [pathExpr, permissionExpr, handlerExpr], ROUTE_EXAMPLE);
		final template = switch pathExpr.expr {
			case EConst(CString(value, _)): value;
			case EObjectDecl(fields):
				final names = [for (field in fields) field.field].join(", ");
				PluginErrors.RouteArgumentsObject.fail("`" + label + "` is given the object `{" + PluginError.quote(names) + "}` in place of its arguments",
					routeArguments(label, fields), pathExpr.pos);
			case _: PluginErrors.NotStringLiteral.fail("`" + label + "` path is `" + PluginError.quote(ExprTools.toString(pathExpr))
					+ "`, not a string literal", "\"/todos/{id}\"", pathExpr.pos);
		};
		// The path as messages show it.
		final shownPath = "`" + label + "` path `" + PluginError.quote(template) + "`";
		final parts = switch RestRules.template(template) {
			case ValidTemplate(parts): parts;
			case InvalidTemplate(problem): refuseTemplate(shownPath, template, problem, pathExpr.pos);
		};
		final display = PluginError.quote(method + " " + restNamespace + template);
		final route = "`" + label + "` route `" + display + "`";
		// The call as a fix writes it, with the path as written.
		final call = label + "(\"" + PluginError.quote(template) + "\", ";
		final noHandler = handlerExpr == null || isNullLiteral(handlerExpr);
		if (permissionExpr == null || isNullLiteral(permissionExpr) || (noHandler && !isPermissionExpr(permissionExpr))) {
			// With two arguments and the second not a permission, the handler is in the permission's place.
			final handlerArgument = noHandler ? permissionExpr : handlerExpr;
			final handlerText = handlerArgument == null
				|| isNullLiteral(handlerArgument) ? "Todos.show" : PluginError.quote(ExprTools.toString(handlerArgument));
			PluginErrors.RouteWithoutPermission.fail(route + " declares no permission", call + "UserCan(EditPosts), " + handlerText + ")", position);
		}
		if (noHandler) {
			PluginErrors.RouteWithoutHandler.fail(route + " has no handler", call + PluginError.quote(ExprTools.toString(permissionExpr)) + ", Todos.show)",
				position);
		}
		final permission = routePermission(permissionExpr, label);
		final handler = routeHandler(handlerExpr, label, method, template, parts, pathExpr.pos);
		final path = RestRules.pattern(parts, name -> switch Lambda.find(handler.parameters, parameter -> parameter.name == name).type {
			case HookInt: RestRules.INT_PATTERN;
			case _: RestRules.STRING_PATTERN;
		});
		final groups = switch RestRules.check(path) {
			case ValidPath(groups): groups;
			case InvalidPath(problem): refusePath(shownPath, template, path, problem, pathExpr.pos);
		};
		if (Lambda.exists(parts, part -> switch part {
			case Value(_, own): own != null;
			case Literal(_): false;
		})) {
			checkRoutePattern(shownPath, template, "/" + restNamespace + path, pathExpr.pos);
		}
		final names = [
			for (part in parts)
				switch part {
					case Value(name, _):
						name;
					case Literal(_):
						continue;
				}
		];
		if (groups.join(",") != names.join(",")) {
			// The template check refuses a named group in a value's own pattern, so the groups are the values.
			PluginErrors.WordPressHxDefect.fail(shownPath + " gives the route pattern the groups `" + groups.join(", ") + "` for the values `"
				+ names.join(", ") + "`", pathExpr.pos);
		}
		final namedPath = [
			for (part in parts)
				switch part {
					case Literal(text):
						text;
					case Value(name, _):
						"{" + name + "}";
				}
		].join("");
		final shape:RouteShape = {
			display: display,
			method: method,
			clientName: method + " " + namedPath,
			key: RestRules.routeKey(restNamespace, path),
			pattern: "/" + restNamespace + path,
			segments: routeSegments(parts, handler.parameters)
		};
		checkRouteOrder(shape, route, position);
		final sameName = Lambda.find(routeShapes, existing -> existing.clientName == shape.clientName);
		if (sameName != null) {
			PluginErrors.RouteNamedTwice.fail(route + " has the same method and value names as `" + sameName.display
				+ "` above, so the REST client would have one name, `" + shape.clientName + "`, for both",
				namedPath, position);
		}
		routeShapes.push(shape);
		final ability = AbilityMacros.read(optionsExpr, label, method, display, permission, abilityRoutes);
		if (ability != null) {
			abilityRoutes.set(ability.name, display);
		}
		routes.push({
			value: {
				method: method,
				namespace: restNamespace,
				path: path,
				permission: permission,
				handler: handler,
				ability: ability
			},
			position: handlerExpr.pos
		});
		return macro wordpresshx.WordPress.RestRoute.collected;
	}

	/**
		Refuse a route that WordPress would never call, or that would make
		an earlier route one that WordPress never calls.

		WordPress 7.0 stores routes by pattern: a route whose pattern is
		already registered joins the routes of that pattern, in the place of
		the first of them (`WP_REST_Server::register_route`). For a request,
		it walks the patterns in that order and calls the first route whose
		pattern matches the path and that serves the request's method
		(`match_request_to_handler`). So only routes with the same method can
		hide each other, and a route that joins an earlier pattern is checked
		in that pattern's place: after `GET /todos/{name}`, a later
		`POST /todos/{name}` is checked before `POST /todos/latest` declared
		between them.
	**/
	static function checkRouteOrder(shape:RouteShape, route:String, position:Position):Void {
		final place = placeOf(shape.pattern, routeShapes.length);
		for (index in 0...routeShapes.length) {
			final existing = routeShapes[index];
			if (existing.method != shape.method) {
				continue;
			}
			final existingPlace = placeOf(existing.pattern, index);
			if (existing.key == shape.key) {
				// A route that joins an earlier pattern is checked in that pattern's place, before the one above.
				final called = existingPlace <= place ? "WordPress calls only the first" : "WordPress keeps this route with `"
					+ routeShapes[place].display + "`, the first route of its path, so it calls this route and never the one above";
				PluginErrors.DuplicateRoute.fail(route + " matches the same requests as `" + existing.display + "` above, and " + called, position);
			}
			if (existingPlace < place && covers(existing.segments, shape.segments)) {
				final problem = route
					+ " is unreachable: `"
					+ existing.display
					+ "` above matches every request that it matches, and WordPress calls the first route that matches";
				PluginErrors.UnreachableRoute.fail(problem, shape.display, existing.display, position);
			}
			if (existingPlace > place && covers(shape.segments, existing.segments)) {
				final first = routeShapes[place].display;
				final problem = route + " makes `" + existing.display + "` above unreachable: WordPress keeps it with `" + first
					+ "`, the first route of its path, and checks it before `" + existing.display + "`, which it matches entirely";
				PluginErrors.UnreachableRoute.fail(problem, existing.display, first, position);
			}
		}
	}

	/** The index of the first collected route with this pattern, or `fallback` when none has it: the place where WordPress checks the pattern's routes. */
	static function placeOf(pattern:String, fallback:Int):Int {
		for (index in 0...routeShapes.length) {
			if (routeShapes[index].pattern == pattern) {
				return index;
			}
		}
		return fallback;
	}

	/**
		Compile a route that has a pattern of its own as WordPress 7.0 matches
		it, `preg_match( '@^' . $route . '$@i', $path )` in
		`WP_REST_Server::match_request_to_handler`
		(wp-includes/rest-api/class-wp-rest-server.php), with the `php` on the
		PATH, which the build's PHP quality gate also runs. `RestRules.check`
		reads the pattern's groups but not every PCRE rule: with `[z-a]` or
		`x{2,1}` preg_match fails on every request, so the route would never
		match. An editor's display request collects no route, so it never
		runs `php` (`isDisplayRequest`).
	**/
	static function checkRoutePattern(shownPath:String, template:String, route:String, position:Position):Void {
		final subject = shownPath + " has a pattern of its own, which the build compiles with `php` as WordPress does, but `php`";
		final process = try {
			new Process("php", ["-n", "-r", PREG_CHECK, "--", route]);
		} catch (failure:haxe.Exception) {
			PluginErrors.PhpNotRunnable.fail(subject + " did not start: " + PluginError.quote(failure.message), position);
		}
		final output = process.stdout.readAll().toString();
		final errors = process.stderr.readAll().toString();
		final code = process.exitCode();
		process.close();
		if (code == 0 && output == PREG_VALID) {
			return;
		}
		if (code == 0 && StringTools.startsWith(output, PREG_REFUSED)) {
			PluginErrors.PatternRefused.fail(shownPath + " gives WordPress the route pattern `" + PluginError.quote("^" + route + "$")
				+ "`, which PHP's PCRE refuses: " + PluginError.quote(output.substr(PREG_REFUSED.length)),
				PluginError.quote(template), position);
		}
		final printed = StringTools.trim(errors + output);
		PluginErrors.PhpNotRunnable.fail(subject + " exited with code " + code + (printed.length == 0 ? "" : ": " + PluginError.quote(printed)), position);
	}

	/**
		PHP that compiles the route in its first argument as WordPress
		matches it and prints `valid`, or `refused: ` and the reason from
		PHP's warning.
	**/
	static inline final PREG_CHECK = "set_error_handler(static function (int $severity, string $message): bool {"
		+ " echo 'refused: ', str_replace('preg_match(): Compilation failed: ', '', $message); return true; });"
		+ " if (false !== preg_match('@^' . $argv[1] . '$@i', '')) { echo 'valid'; }";

	static inline final PREG_VALID = "valid";
	static inline final PREG_REFUSED = "refused: ";

	/**
		The arguments of a route written as one object, as the call takes
		them: its `path`, `permission` and `handler`, each as written, and an
		example for each one that it lacks.
	**/
	static function routeArguments(label:String, fields:Array<ObjectField>):String {
		final written = [
			for (field in fields)
				field.field => PluginError.quote(ExprTools.toString(field.expr))
		];
		return label + "(" + (written.get("path") ?? "\"/todos/{id}\"") + ", " + (written.get("permission") ?? "UserCan(EditPosts)") + ", "
			+ (written.get("handler") ?? "Todos.show") + ")";
	}

	/** Report the first rule of a path template that `template` breaks; `shownPath` names it, such as "`Rest.get` path `/todos/{id`". */
	static function refuseTemplate<T>(shownPath:String, template:String, problem:RestTemplateProblem, position:Position):T {
		final syntax = switch problem {
			case ValueTwice(name):
				return PluginErrors.PathValueTwice.fail(shownPath + " names `{" + name + "}` twice", "{" + name + "}", position);
			case PatternProblem(name, pattern):
				return refusePattern(shownPath, template, "{" + name + "}", pattern, position);
			case NoLeadingSlash: "does not start with `/`";
			case ValueWithoutName: "has `{` without a value name after it";
			case UnclosedValue(name): "leaves `{" + name + "` open";
			case ValueCharacter(name, character): "has `" + PluginError.quote(character) + "` after `{" + name + "`, not `}` or `:`";
			case UnclosedPattern(name): "leaves the pattern of `{" + name + ":` open";
			case EmptyPattern(name): "gives `{" + name + ":}` an empty pattern";
			case CloseWithoutOpen: "has `}` without `{`";
			case LiteralCharacter(character):
				"has `" + PluginError.quote(character) + "` outside braces, where text is literal: letters, digits, `/`, `-`, `_`, `.` and `~`";
		};
		return PluginErrors.RoutePathSyntax.fail(shownPath + " " + syntax, PATH_EXAMPLE, position);
	}

	/** Report why the own pattern of `value`, such as `{id}`, cannot stand on its own as the value's group. */
	static function refusePattern<T>(shownPath:String, template:String, value:String, problem:RestPatternProblem, position:Position):T {
		final subject = shownPath + " gives `" + value + "` a pattern";
		return switch problem {
			case NamedGroup(opening):
				PluginErrors.PatternNamesGroup.fail(subject + " with the named group `" + PluginError.quote(opening) + "`, but the value is itself the group",
					PluginError.quote(opening), value, position);
			case UnopenedGroup:
				PluginErrors.PatternUnbalanced.fail(subject + " that closes a group that it did not open, which would end the value early", value, position);
			case OpenGroup:
				PluginErrors.PatternUnbalanced.fail(subject + " that leaves a group open", value, position);
			case OpenClass:
				PluginErrors.PatternUnbalanced.fail(subject + " that leaves a character class open", value, position);
			case ControlEscape:
				PluginErrors.PatternRefused.fail(subject + " that uses `\\c`, which PCRE reads together with the next character as one control character",
					PluginError.quote(template), position);
		};
	}

	/**
		Report the first rule of a route pattern that `path`, the pattern of
		`template`, breaks. The template check admits literal text that keeps
		every rule, so apart from the length and the slashes at either end,
		the rule is broken by a value's own pattern.
	**/
	static function refusePath<T>(shownPath:String, template:String, path:String, problem:RestPathProblem, position:Position):T {
		final rule = switch problem {
			case PathLength:
				final found = path.length < 2 ? "is `/` alone, without a route after the namespace" : "gives a route pattern of "
					+ path.length
					+ " characters, more than the 240 that a route pattern may hold";
				return PluginErrors.RoutePathSyntax.fail(shownPath + " " + found, PATH_EXAMPLE, position);
			case EdgeSlash:
				final found = StringTools.endsWith(path, "/") ? "ends with `/`" : "starts with `//`";
				return PluginErrors.RoutePathSyntax.fail(shownPath + " " + found + ", a slash that WordPress removes when it registers the route",
					PATH_EXAMPLE, position);
			case NotPrintable(" "): "holds a space";
			case NotPrintable(character): "holds `" + PluginError.quote(character) + "`, which is not printable ASCII";
			case AtSign: "holds `@`, which WordPress uses to delimit the route pattern";
			case LoneBackslash: "ends with a lone `\\`";
			case QuotedText: "quotes text with `\\Q...\\E`";
			case PathControlEscape: "uses `\\c`, which PCRE reads together with the next character as one control character";
			case PosixClass: "uses a POSIX class such as `[:alpha:]`";
			case GroupName: "names a group with a name that is not an identifier";
			case GroupTwice(name): "names the group `" + name + "` twice";
			case GroupKind(opening): "opens the group `" + PluginError.quote(opening) + "`, which is not `(...)`, `(?:...)` or a lookaround group";
			case PathUnopenedGroup: "closes a group that it did not open";
			case OptionalGroup: "makes a named group optional";
			case PathOpenClass: "leaves a character class open";
			case PathOpenGroup: "leaves a group open";
		};
		return PluginErrors.PatternRefused.fail(shownPath + " has a pattern that " + rule, PluginError.quote(template), position);
	}

	/** The `restNamespace` option: a literal plugin/version prefix outside WordPress's own namespaces. */
	static function checkedRestNamespace(expression:Expr):String {
		final namespace = switch expression.expr {
			case EConst(CString(value, _)): value;
			case _: PluginErrors.NotStringLiteral.fail("`WordPress.plugin` `restNamespace` is `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not a string literal",
					"restNamespace: \"" + pluginRestNamespace() + "\"", expression.pos);
		};
		if (!RestRules.validNamespace(namespace)) {
			PluginErrors.InvalidRestNamespace.fail("`restNamespace` `" + PluginError.quote(namespace) + "` " + restNamespaceRule(namespace),
				suggestedRestNamespace(namespace), expression.pos);
		}
		if (RestRules.coreNamespace(namespace)) {
			PluginErrors.RestNamespaceTaken.fail("`restNamespace` `" + namespace + "` is a namespace in which WordPress 7.0 registers its own routes",
				pluginRestNamespace(), expression.pos);
		}
		return namespace;
	}

	/**
		A REST namespace of the plugin's own, for a fix: the plugin slug and
		`/v1`, or for a slug that WordPress registers routes under, the slug,
		`-plugin` and `/v1`.
	**/
	static function pluginRestNamespace():String {
		final slug = Context.definedValue("wordpress-hx-project-id") ?? "plugin";
		final namespace = RestRules.defaultNamespace(slug);
		return RestRules.coreNamespace(namespace) ? slug + "-plugin/v1" : namespace;
	}

	/** Which rule of a REST namespace `namespace` breaks: lowercase words joined by hyphens, a `/` and a version such as `v1`. */
	static function restNamespaceRule(namespace:String):String {
		final slash = namespace.indexOf("/");
		final vendor = slash < 0 ? namespace : namespace.substr(0, slash);
		for (index in 0...vendor.length) {
			final character = vendor.charAt(index);
			if (character >= "A" && character <= "Z") {
				return "has the capital letter `" + character + "`";
			}
			if (!(character >= "a" && character <= "z") && !(character >= "0" && character <= "9") && character != "-") {
				return "has the character `" + PluginError.quote(character) + "`";
			}
		}
		if (vendor.length == 0) {
			return slash < 0 ? "is empty" : "starts with `/`";
		}
		if (StringTools.startsWith(vendor, "-")) {
			return "starts with a hyphen";
		}
		if (StringTools.endsWith(vendor, "-")) {
			return slash < 0 ? "ends with a hyphen" : "has a hyphen before `/`";
		}
		if (vendor.indexOf("--") >= 0) {
			return "has two hyphens in a row";
		}
		if (slash < 0) {
			return "has no `/` and version after its name, such as `/v1`";
		}
		final version = namespace.substr(slash + 1);
		return version.length == 0 ? "ends with `/`, without a version such as `v1`" : "ends with `"
			+ PluginError.quote(version)
			+ "`, not a version such as `v1`";
	}

	/** `namespace` as a REST namespace: the words of its first part, lowercase and joined by hyphens, and its version or `v1`. */
	static function suggestedRestNamespace(namespace:String):String {
		final slash = namespace.indexOf("/");
		final words = [
			for (word in ~/[^a-z0-9]+/g.split((slash < 0 ? namespace : namespace.substr(0, slash)).toLowerCase()))
				if (word.length > 0) word
		];
		final version = slash < 0 ? "" : namespace.substr(slash + 1);
		final suggested = words.join("-") + "/" + (~/^v[0-9]+$/.match(version) ? version : "v1");
		return words.length == 0 || RestRules.coreNamespace(suggested) ? pluginRestNamespace() : suggested;
	}

	static function routePermission(expression:Expr, label:String):PluginRoutePermission {
		final written = PluginError.quote(ExprTools.toString(expression));
		final castAt = castPosition(expression);
		if (castAt != null) {
			PluginErrors.PermissionNotInPlace.fail("`"
				+ label
				+ "` permission `"
				+ written
				+ "` converts a value to `Capability`, which would admit any capability name", "UserCan(EditPosts)",
				castAt);
		}
		final typed = Context.typeExpr({expr: ECheckType(expression, macro :wordpresshx.WordPress.Permission), pos: expression.pos});
		return switch unwrap(typed).expr {
			case TField(_, FEnum(owner, field)) if (isApiType(owner.get().module, owner.get().name, "Permission")
				&& field.name == "Public"):
				RoutePublic;
			case TCall({expr: TField(_, FEnum(owner, field))}, [argument])
				if (isApiType(owner.get().module, owner.get().name, "Permission") && field.name == "UserCan"):
				RouteCapability(routeCapability(argument, permissionArgument(expression)));
			case _:
				PluginErrors.PermissionNotInPlace.fail("`" + label + "` permission `" + written + "` is not `Public` or `UserCan(...)` written in the call",
					"UserCan(EditPosts)", expression.pos);
		};
	}

	/** The argument of a permission written as a call, such as `EditPosts` in `UserCan(EditPosts)`, or null. */
	static function permissionArgument(expression:Expr):Null<Expr> {
		return switch expression.expr {
			case EParenthesis(inner): permissionArgument(inner);
			case ECall(_, [argument]): argument;
			case _: null;
		};
	}

	/**
		The name of a `Capability` constant, or of a `Capability.custom` call
		with a literal name outside the refused names. `written` is the
		argument of `UserCan` as the source writes it, for reports.
	**/
	static function routeCapability(argument:TypedExpr, written:Null<Expr>):String {
		final shownCapability = PluginError.quote(written == null ? TypedExprTools.toString(argument, true) : ExprTools.toString(written));
		final constant = constantString(argument);
		if (constant != null) {
			final subject = "`" + shownCapability + "` is the capability `" + PluginError.quote(constant) + "`";
			checkCapabilityName(subject, constant, argument.pos);
			if (!capabilityConstants().exists(constant)) {
				// A value converted to Capability elsewhere, such as an inline constant that a conversion made.
				final example = "UserCan(Capability.custom(\"" + constant + "\"))";
				PluginErrors.PermissionNotInPlace.fail(subject + ", not a `Capability` constant or a `Capability.custom` call", example, argument.pos);
			}
			return constant;
		}
		return switch unwrap(argument).expr {
			case TCall({expr: TField(_, FStatic(owner, field))}, [custom])
				if (isApiType(owner.get().module, owner.get().name, "Capability_Impl_") && field.get().name == "custom"):
				final literal = constantString(custom);
				if (literal == null) {
					final name = switch written == null ? null : permissionArgument(written) {
						case null: TypedExprTools.toString(custom, true);
						case nameExpr: ExprTools.toString(nameExpr);
					};
					PluginErrors.NotStringLiteral.fail("`Capability.custom` name is `" + PluginError.quote(name) + "`, not a string literal",
						"Capability.custom(\"manage_recipes\")", custom.pos);
				}
				checkCapabilityName("`Capability.custom` names `" + PluginError.quote(literal) + "`", literal, argument.pos);
				refuseCustomCapability(literal, argument.pos);
				literal;
			case _:
				PluginErrors.PermissionNotInPlace.fail("The capability of `UserCan` is `"
					+ shownCapability
					+ "`, not a `Capability` constant or a `Capability.custom` call written in place",
					"UserCan(EditPosts)", argument.pos);
		};
	}

	/**
		Refuse a capability name outside the alphabet of capability names, or
		one that may not guard a route (`RestRules.capabilityRefusal`).
		`subject` names the capability, such as "`Capability.custom` names
		`exist`".
	**/
	static function checkCapabilityName(subject:String, name:String, position:Position):Void {
		if (!RestRules.validCapability(name)) {
			PluginErrors.InvalidCapabilityName.fail(subject + ", which " + capabilityRule(name), suggestedCapability(name), position);
		}
		switch RestRules.capabilityRefusal(name) {
			case null:
			case EveryUser:
				PluginErrors.CapabilityRefused.fail(subject + ", which every user has, so the route would be public", "`Public`", position);
			case NoUser:
				PluginErrors.CapabilityRefused.fail(subject + ", which no user has, so nobody could call the route",
					"`UserCan` with a capability that some users have, such as `UserCan(ManageOptions)`", position);
			case ObjectCapability:
				PluginErrors.CapabilityRefused.fail(subject
					+ ", which WordPress checks for one object, whose ID a route's permission check does not pass, so the check always fails",
					"`UserCan` with a capability that needs no object, such as `UserCan(EditPosts)`", position);
			case PrimitiveWithoutObject(primitive):
				final required = writtenCapability(primitive);
				PluginErrors.CapabilityRefused.fail(subject
					+ ", which WordPress checks for one object; without an object ID it checks `"
					+ primitive
					+ "`",
					"`UserCan("
					+ required
					+ ")`", position);
		}
	}

	/** Refuse a `Capability.custom` name that is a role or a user level, or that is almost a WordPress capability (`RestRules.customCapabilityRefusal`). */
	static function refuseCustomCapability(name:String, position:Position):Void {
		final subject = "`Capability.custom` names `" + name + "`, which is ";
		switch RestRules.customCapabilityRefusal(name) {
			case null:
			case RoleName(instead):
				PluginErrors.CustomCapabilityMistaken.fail(subject + "a role, not a capability", writtenCapability(instead), position);
			case UserLevel(instead):
				PluginErrors.CustomCapabilityMistaken.fail(subject + "a user level, which WordPress 3.0 replaced with capabilities",
					writtenCapability(instead), position);
			case NearCore(core):
				final slug = Context.definedValue("wordpress-hx-project-id") ?? "plugin";
				PluginErrors.CustomCapabilityNear.fail(subject + "one letter or swap away from WordPress's `" + core + "`", writtenCapability(core),
					writtenCapability(suggestedCapability(slug + "_" + name)), position);
		}
	}

	/** How an author writes the capability `name`: its `Capability` constant, or `Capability.custom`. */
	static function writtenCapability(name:String):String {
		return capabilityConstants().get(name) ?? "Capability.custom(\"" + name + "\")";
	}

	/** Which rule of a capability name `name` breaks: lowercase letters, digits and underscores that start with a letter. */
	static function capabilityRule(name:String):String {
		if (name.length == 0) {
			return "is empty";
		}
		for (index in 0...name.length) {
			final character = name.charAt(index);
			if (character >= "A" && character <= "Z") {
				return "has the capital letter `" + character + "`";
			}
			if (!(character >= "a" && character <= "z") && !(character >= "0" && character <= "9") && character != "_") {
				return character == " " ? "has a space" : "has the character `" + PluginError.quote(character) + "`";
			}
		}
		return "starts with `" + name.charAt(0) + "`, not a lowercase letter";
	}

	/** `name` as a capability name: its words of letters and digits, lowercase and joined by `_`, after a letter. */
	static function suggestedCapability(name:String):String {
		final words = [for (word in ~/[^a-z0-9]+/g.split(name.toLowerCase())) if (word.length > 0) word];
		final suggested = words.join("_");
		final slug = Context.definedValue("wordpress-hx-project-id") ?? "plugin";
		return suggested.length == 0 ? "manage_" + slug.split("-").join("_") : RestRules.validCapability(suggested) ? suggested : "manage_" + suggested;
	}

	/** How many typedefs one answer may nest: a backstop against a generic typedef that grows without repeating. */
	static inline final MAX_TYPEDEF_DEPTH = 32;

	/**
		The start of a place in an answer, such as "response field `next`
		item field `next` ...": at the depth limit the place repeats one step
		per typedef, so it is cut after `PLACE_LENGTH` characters, at a space.
	**/
	static function shortPlace(place:String):String {
		final cut = place.lastIndexOf(" ", PLACE_LENGTH);
		return place.length <= PLACE_LENGTH || cut < 0 ? place : place.substr(0, cut) + " ...";
	}

	static inline final PLACE_LENGTH = 60;

	/**
		A source file's path inside the class path that holds it, with `/`
		separators, such as `wordpresshx/api/Post.hx`; the full path when no
		class path holds it. Symbolic links are resolved on both sides.
	**/
	static function moduleKey(file:String):String {
		final full = normalPath(file);
		var best:Null<String> = null;
		for (root in Context.getClassPath()) {
			final base = normalPath(root == "" ? "." : root);
			final prefix = StringTools.endsWith(base, "/") ? base : base + "/";
			if (StringTools.startsWith(full, prefix) && (best == null || prefix.length > best.length)) {
				best = prefix;
			}
		}
		return best == null ? full : full.substr(best.length);
	}

	static function normalPath(path:String):String {
		final full = FileSystem.exists(path) ? FileSystem.fullPath(path) : FileSystem.absolutePath(path);
		return full.split("\\").join("/");
	}

	/** The `Capability` constants by their values, such as `edit_posts` => `EditPosts`, read from the enum abstract itself. */
	static function capabilityConstants():Map<String, String> {
		final constants = new Map<String, String>();
		switch Context.getType("wordpresshx.WordPress.Capability") {
			case TAbstract(reference, _):
				for (field in ClosedSet.constantFields(reference.get())) {
					final value = field.expr();
					final name = value == null ? null : constantString(value);
					if (name != null) {
						constants.set(name, field.name);
					}
				}
			case _:
		}
		return constants;
	}

	/** The position of the first type conversion (an `ECast` node) in an expression, or null. */
	static function castPosition(expression:Expr):Null<Position> {
		var found:Null<Position> = null;
		function visit(node:Expr):Void {
			if (found != null) {
				return;
			}
			switch node.expr {
				case ECast(_, _):
					found = node.pos;
				case _:
					ExprTools.iter(node, visit);
			}
		}
		visit(expression);
		return found;
	}

	/** Whether an expression is written as a permission: `Public` or `UserCan(...)`, qualified or not. */
	static function isPermissionExpr(expression:Expr):Bool {
		return switch expression.expr {
			case EParenthesis(inner): isPermissionExpr(inner);
			case EConst(CIdent("Public")) | EField(_, "Public"): true;
			case ECall({expr: EConst(CIdent("UserCan")) | EField(_, "UserCan")}, _): true;
			case _: false;
		};
	}

	/**
		The segments of a route path between slashes, or null when a value
		has a pattern of its own: a raw pattern can match anything, so the
		unreachable-route check does not compare it.
	**/
	static function routeSegments(parts:Array<RestTemplatePart>, parameters:Array<PluginHookParameter>):Null<Array<RouteSegment>> {
		final segments:Array<Array<String>> = [];
		var current:Null<Array<String>> = null;
		for (part in parts) {
			switch part {
				case Literal(text):
					for (index in 0...text.length) {
						final character = text.charAt(index);
						if (character == "/") {
							current = [];
							segments.push(current);
						} else if (current != null) {
							current.push(character.toLowerCase());
						}
					}
				case Value(_, pattern) if (pattern != null):
					return null;
				case Value(name, _):
					final parameter = Lambda.find(parameters, candidate -> candidate.name == name);
					if (current == null || parameter == null) {
						return null;
					}
					// A value is never a single character, so it cannot be mistaken for literal text.
					current.push(parameter.type == HookInt ? "{d}" : "{s}");
			}
		}
		return [
			for (atoms in segments)
				if (atoms.length == 1 && atoms[0] == "{d}") {
					SegmentDigits;
				} else if (atoms.length == 1 && atoms[0] == "{s}") {
					SegmentAny;
				} else if (atoms.indexOf("{d}") < 0 && atoms.indexOf("{s}") < 0) {
					SegmentText(atoms.join(""));
				} else {
					SegmentMixed(atoms.join(""));
				}
		];
	}

	/**
		Whether every path that the second route matches also matches the
		first. Values match no `/`, so the paths must have the same number of
		segments; each segment of the first must match all of the second's.
		A `{name}` String value matches every segment, one that mixes text
		and values included; a mixed segment matches only an identical one.
		False whenever either route has a raw pattern or a segment this check
		cannot decide. Methods are not compared here: `checkRouteOrder`
		compares only routes with the same method.
	**/
	static function covers(first:Null<Array<RouteSegment>>, second:Null<Array<RouteSegment>>):Bool {
		if (first == null || second == null || first.length != second.length) {
			return false;
		}
		for (index in 0...first.length) {
			final covered = switch [first[index], second[index]] {
				case [SegmentAny, SegmentText(text)]: text.length > 0;
				case [SegmentAny, _]: true;
				case [SegmentDigits, SegmentDigits]: true;
				case [SegmentDigits, SegmentText(text)]: text.length > 0 && ~/^[0-9]+$/.match(text);
				case [SegmentText(left), SegmentText(right)]: left == right;
				case [SegmentMixed(left), SegmentMixed(right)]: left == right;
				case _: false;
			};
			if (!covered) {
				return false;
			}
		}
		return true;
	}

	/**
		The handler of a route: its path values, by name, then optional query
		values in the parameter `query`, then, for a route that is not `GET`,
		an optional JSON body in the parameter `body`, then its settings
		objects.
	**/
	static function routeHandler(expression:Expr, label:String, method:PluginRouteMethod, template:String, parts:Array<RestTemplatePart>,
			pathPosition:Position):PluginRouteHandler {
		final callback = staticMethod(expression, "`" + label + "` handler");
		final role = "`" + label + "` handler `" + callback.display + "`";
		final markup = markupPackage();
		if (markup != null && inMarkupPackage(callback.className)) {
			PluginErrors.CallbackInMarkupPackage.fail(role + " is in the markup package `" + markup + "`, which only renders HTML", callback.display, markup,
				expression.pos);
		}
		final pathArguments = settingsSplit(callback.arguments);
		final names = [
			for (part in parts)
				switch part {
					case Value(name, _):
						name;
					case Literal(_):
						continue;
				}
		];
		for (name in names) {
			if (!Lambda.exists(callback.arguments.slice(0, pathArguments), argument -> argument.name == name)) {
				PluginErrors.PathValueWithoutParameter.fail("`" + label + "` path `" + PluginError.quote(template) + "` names `{" + name + "}`, but " + role
					+ " takes no parameter `" + name + "`",
					name + ":String", callback.display, pathPosition);
			}
		}
		final values = callback.arguments.slice(0, pathArguments);
		// Whether the handler takes a parameter of this name that is not a path value.
		final takes = (name:String) -> names.indexOf(name) < 0 && Lambda.exists(values, argument -> argument.name == name);
		final parameters:Array<PluginHookParameter> = [];
		var query:Null<Array<PluginQueryField>> = null;
		var body:Null<Array<PluginBodyField>> = null;
		for (argument in values) {
			final parameter = role + " parameter `" + argument.name + "`";
			if (names.indexOf(argument.name) < 0) {
				if (argument.name == QUERY_PARAMETER) {
					if (body != null) {
						PluginErrors.QueryOutOfOrder.fail(role + " takes `query` after `body`, but the query values come before the body", "before `body`",
							expression.pos);
					}
					final fields = queryFields(argument, role, parameter, callback.display, expression.pos);
					for (field in fields) {
						if (names.indexOf(field.name) >= 0) {
							PluginErrors.QueryFieldNamedLikePathValue.fail(role
								+ " query field `"
								+ field.name
								+ "` has the name of the path value `{"
								+ field.name
								+ "}`, but WordPress checks a path value and a query value of one name against one schema",
								field.name, field.name
								+ "Filter", expression.pos);
						}
					}
					query = fields;
					continue;
				}
				if (argument.name == BODY_PARAMETER) {
					if (method == RouteGet) {
						PluginErrors.BodyOnReadRoute.fail(role + " takes `body`, but a `GET` request sends no JSON body", expression.pos);
					}
					final fields = bodyFields(argument, role, parameter, callback.display, expression.pos);
					for (field in fields) {
						if (names.indexOf(field.name) >= 0) {
							PluginErrors.BodyFieldNamedLikePathValue.fail(role
								+ " body field `"
								+ field.name
								+ "` has the name of the path value `{"
								+ field.name
								+ "}`, and WordPress checks a body field of that name against the path value's schema before the route runs",
								field.name, expression.pos);
						}
					}
					body = fields;
					continue;
				}
				if (isRecordType(argument.t)) {
					recordParameter(argument.name, parameter + " has the record type `" + PluginError.typeText(argument.t) + "`", method, template, names,
						takes, expression.pos);
				}
				final value = "{" + argument.name + "}";
				final extended = PluginError.quote(StringTools.endsWith(template, "/") ? template : template + "/") + value;
				PluginErrors.ParameterNotInPath.fail(parameter + " is not in the path `" + PluginError.quote(template) + "`", value, extended, expression.pos);
			}
			if (query != null) {
				PluginErrors.QueryOutOfOrder.fail(role
					+ " takes `query` before the path value `"
					+ argument.name
					+ "`, but the path values come first",
					"after `"
					+ argument.name
					+ "`", expression.pos);
			}
			if (body != null) {
				PluginErrors.BodyBeforePathValue.fail(role + " takes `body` before the path value `" + argument.name + "`, but the path values come first",
					argument.name, expression.pos);
			}
			if (argument.opt) {
				PluginErrors.OptionalParameter.fail(parameter + " is optional, but the path always holds its value", argument.name, expression.pos);
			}
			if (PhpTargetRules.isSuperglobal(argument.name)) {
				PluginErrors.SuperglobalParameter.fail(parameter + " has the name of the PHP superglobal `$" + argument.name
					+ "`, which PHP does not allow as a parameter name", argument.name,
					StringTools.replace(argument.name, "_", "").toLowerCase(), expression.pos);
			}
			if (PhpTargetRules.REST_ADAPTER_VARIABLES.indexOf(argument.name) >= 0) {
				final problem = parameter + " has the name of `$" + argument.name + "`, a variable that the generated PHP of the route already uses";
				PluginErrors.ParameterNameTaken.fail(problem, argument.name, argument.name + "Value", expression.pos);
			}
			parameters.push({name: argument.name, type: pathParameterType(argument.t, parameter, callback.display, expression.pos)});
		}
		if (query != null && body != null) {
			// WordPress checks every value of a name that the route registers, the body's included.
			for (field in query) {
				if (Lambda.exists(body, bodyField -> bodyField.name == field.name)) {
					PluginErrors.QueryFieldNamedLikeBodyField.fail(role
						+ " query field `"
						+ field.name
						+ "` has the name of the body field `"
						+ field.name
						+ "`, and WordPress checks a body field of that name against the query value's schema before the route runs",
						field.name, expression.pos);
				}
			}
		}
		final result = routeResult(callback.result, role, callback.display, expression.pos);
		final leading = method == RouteGet ? "the route's path values and its query values" : "the route's path values, its query values and its body";
		return {
			className: callback.className,
			methodName: callback.methodName,
			parameters: parameters,
			query: query,
			body: body,
			settings: settingsParameters(callback.arguments.slice(pathArguments), "`" + label + "` handler", callback.display, leading, expression.pos),
			response: result.response,
			nullable: result.nullable,
			location: callback.location
		};
	}

	/**
		Refuse a record parameter that is neither `query` nor `body`. The fix
		names what the parameter can become: the JSON body when the route
		has none yet, the query values otherwise, or the record that already
		takes them, or the path value that holds the name. `record` names the
		parameter and its type in the report; `takes` tells whether the
		handler takes a parameter of a name outside the path.
	**/
	static function recordParameter(name:String, record:String, method:PluginRouteMethod, template:String, names:Array<String>, takes:String->Bool,
			position:Position):Void {
		if (method != RouteGet && takes(BODY_PARAMETER)) {
			PluginErrors.RecordBesideBody.fail(record + ", but the request sends one JSON body, which `body` already takes", name, position);
		}
		if (method != RouteGet && names.indexOf(BODY_PARAMETER) >= 0) {
			PluginErrors.PathValueNamedRecord.fail(record
				+ ", and the path `"
				+ PluginError.quote(template)
				+ "` names `{body}`, so no parameter can take the name `body` that receives the JSON body",
				"{body}", "{bodyId}", position);
		}
		final bodyFree = method != RouteGet;
		final queryFree = names.indexOf(QUERY_PARAMETER) < 0 && !takes(QUERY_PARAMETER);
		if (!bodyFree && takes(QUERY_PARAMETER)) {
			PluginErrors.RecordBesideQuery.fail(record + ", but the request has one query string, which `query` already takes", name, position);
		}
		if (!bodyFree && !queryFree) {
			PluginErrors.PathValueNamedRecord.fail(record
				+ ", and the path `"
				+ PluginError.quote(template)
				+ "` names `{query}`, so no parameter can take the name `query` that receives the query string",
				"{query}", "{queryId}", position);
		}
		final only = bodyFree
			&& queryFree ? "the parameters named `body` and `query` take the JSON body and the query string" : bodyFree ? "the parameter named `body` takes the JSON body" : "the parameter named `query` takes the query string";
		final fix = bodyFree ? BODY_PARAMETER : QUERY_PARAMETER;
		PluginErrors.RecordParameterName.fail(record + " and is not in the path `" + PluginError.quote(template) + "`; only " + only, name, fix, position);
	}

	/**
		The fields of a route handler's `query` parameter: a required,
		non-null record whose fields are values that a query string carries
		(`queryValue`). A field may be optional (`?name` or `@:optional`),
		and the handler then reads null for a value the request leaves out,
		or have a `@:default(value)`, which the handler then reads. Every other
		field is required. `parameter` names the parameter in reports, such
		as "`Rest.get` handler `Todos.search` parameter `query`".
	**/
	static function queryFields(argument:{name:String, opt:Bool, t:Type}, role:String, parameter:String, handler:String,
			position:Position):Array<PluginQueryField> {
		if (argument.opt) {
			PluginErrors.OptionalParameter.fail(parameter + " is optional, but the generated PHP always passes the query values", argument.name, position);
		}
		final shown = PluginError.typeText(argument.t);
		var type = argument.t;
		while (true) {
			switch type {
				case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
					PluginErrors.NullableValue.fail(parameter
						+ " has type `"
						+ shown
						+ "`, which may be null, but the generated PHP always passes the query values", shown,
						PluginError.typeText(inner), position);
				case TMono(reference) if (reference.get() == null):
					PluginErrors.TypeNotKnown.fail(noWrittenType(parameter), handler, position);
				case TMono(reference):
					type = reference.get();
				case TLazy(resolve):
					type = resolve();
				case TType(_, _):
					type = Context.follow(type, true);
				case TAnonymous(anonymous):
					return queryRecord(anonymous.get().fields.copy(), role, parameter, handler, position);
				case _:
					final example = "{final ?value:" + (isQueryValue(type) ? shown : "String") + ";}";
					PluginErrors.QueryNotRecord.fail(parameter + " has type `" + shown + "`, not a record", handler, example, position);
			}
		}
	}

	/** The fields of a query record in declaration order (`sortFields`). */
	static function queryRecord(fields:Array<ClassField>, role:String, parameter:String, handler:String, position:Position):Array<PluginQueryField> {
		if (fields.length == 0) {
			PluginErrors.EmptyRecordParameter.fail(parameter + " is a record without fields, so the request could send nothing in it", QUERY_PARAMETER,
				position);
		}
		sortFields(fields);
		final query:Array<PluginQueryField> = [];
		for (field in fields) {
			final place = "query field `" + field.name + "`";
			switch field.kind {
				case FVar(AccNormal, _):
				case _:
					PluginErrors.FieldNotPlain.fail(role + " " + place + " is a property or a method, not a plain field", field.name, position);
			}
			if (RestRules.reservedQueryName(field.name)) {
				PluginErrors.QueryFieldReserved.fail(role
					+ " "
					+ place
					+ " has a name that WordPress reads from the query string itself, as it reads `rest_route` and every name that starts with `_`",
					field.name, unreservedQueryName(field.name), position);
			}
			final optional = field.meta.has(":optional");
			final type = queryValue(optional ? withoutNull(field.type) : field.type, field.name, role, handler, place, position);
			for (entry in field.meta.extract("default")) {
				// Haxe keeps metadata without a colon for macros; WordPressHx reads only @:default.
				final values = [for (parameter in entry.params) ExprTools.toString(parameter)].join(", ");
				PluginErrors.QueryDefaultWithoutColon.fail(role
					+ " "
					+ place
					+ " has `@default("
					+ PluginError.quote(values)
					+ ")`, without the colon of `@:default`, which WordPressHx does not read, so the request would have to send `"
					+ field.name
					+ "`",
					"@:default("
					+ PluginError.quote(values)
					+ ")", position);
			}
			final defaults = field.meta.extract(":default");
			final presence = if (defaults.length == 0) {
				optional ? QueryOptional : QueryRequired;
			} else {
				if (optional) {
					PluginErrors.QueryDefaultOptional.fail(role
						+ " "
						+ place
						+ " has a `@:default` and is optional, but the handler reads the default, never null, when the request leaves it out",
						field.name, position);
				}
				QueryDefault(queryDefault(defaults, type, field, role + " " + place, position));
			};
			query.push({name: field.name, type: type, presence: presence});
		}
		return query;
	}

	/** A name for a query field that WordPress does not read itself, for a fix: the name without its leading `_`. */
	static function unreservedQueryName(name:String):String {
		var start = 0;
		while (start < name.length && name.charAt(start) == "_") {
			start++;
		}
		final rest = name.substr(start);
		return rest.length == 0 ? "value" : RestRules.reservedQueryName(rest) ? "route" : rest;
	}

	/** Whether a type, through typedefs and `Null`, is a `String`, `Int`, `Bool` or an enum abstract: a value that a query string can carry. */
	static function isQueryValue(type:Type):Bool {
		return switch Context.follow(type) {
			case TInst(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "String"): true;
			case TAbstract(reference, []) if (reference.get().pack.length == 0
				&& (reference.get().name == "Int" || reference.get().name == "Bool")): true;
			case TAbstract(reference, []) if (reference.get().meta.has(":enum")): true;
			case _: false;
		};
	}

	/**
		The value of one query field: a `String`, `Int` or `Bool`, or an enum
		abstract over `String` or `Int` with the rules of an answer
		(`responseType`). WordPress converts the query string's text to it
		with the route's `args` schema. A list or a record has no query form
		that this profile reads, and a `Null<T>` is written as an optional
		field.
	**/
	static function queryValue(type:Type, name:String, role:String, handler:String, place:String, position:Position):PluginResponse {
		final shown = PluginError.typeText(type);
		final subject = role + " " + place + " has type `" + shown + "`";
		switch type {
			case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				PluginErrors.NullableValue.fail(subject
					+ ", which may be null; a query value that the request may leave out is written `?"
					+ name
					+ ":"
					+ PluginError.typeText(inner)
					+ "`",
					shown, PluginError.typeText(inner), position);
			case _:
		}
		if (!isQueryValue(type)) {
			PluginErrors.QueryValueType.fail(subject + ", which WordPressHx does not read from a query string yet", name, position);
		}
		return responseType(type, role, handler, place, position, false);
	}

	/**
		The `@:default` of a query field: one literal of the field's type, or
		for an enum abstract the name of one of its constants, such as `Dark`
		or `Shade.Dark`, whose value the plan records. `subject` names the
		field in reports.
	**/
	static function queryDefault(entries:Array<MetadataEntry>, type:PluginResponse, field:ClassField, subject:String, position:Position):PluginQueryDefault {
		final written = entries.length == 1 && entries[0].params.length == 1 ? entries[0].params[0] : null;
		final shown = written == null ? "`@:default` without one value" : "the default `" + PluginError.quote(ExprTools.toString(written)) + "`";
		final refuse:(reason:String,
			example:String) -> PluginQueryDefault = (reason,
				example) -> PluginErrors.QueryDefaultInvalid.fail(subject + " has " + shown + ", which " + reason, field.name, example, position);
		return switch type {
			case ResponseValue(HookInt):
				final value = written == null ? null : intLiteral(written);
				value == null ? refuse("is not a decimal `Int` literal from -2147483648 to 2147483647", "0") : DefaultInt(value);
			case ResponseValue(HookString):
				switch written == null ? null : written.expr {
					case EConst(CString(text, kind)) if (kind != SingleQuotes || text.indexOf("$") < 0): DefaultString(text);
					case _: refuse("is not a `String` literal", "\"text\"");
				}
			case ResponseValue(HookBool):
				switch written == null ? null : written.expr {
					case EConst(CIdent("true")): DefaultBool(true);
					case EConst(CIdent("false")): DefaultBool(false);
					case _: refuse("is not a `Bool` literal", "false");
				}
			case ResponseStringEnum(_) | ResponseIntEnum(_):
				final enumType = switch Context.follow(withoutNull(field.type)) {
					case TAbstract(reference, _): reference.get();
					case _: PluginErrors.WordPressHxDefect.fail(subject + " is an enum abstract that the build cannot read again", position);
				};
				final constants = ClosedSet.constantFields(enumType);
				final named = written == null ? null : constantName(written, enumType);
				final constant = named == null ? null : Lambda.find(constants, candidate -> candidate.name == named);
				final expression = constant == null ? null : constant.expr();
				final text = expression == null ? null : constantString(expression);
				final number = expression == null ? null : constantInt(expression);
				switch type {
					case ResponseStringEnum(_) if (text != null): DefaultString(text);
					case ResponseIntEnum(_) if (number != null): DefaultInt(number);
					case _:
						final abstractName = enumType.pack.concat([enumType.name]).join(".");
						refuse("is not the name of a constant of `" + abstractName + "`", constants.length == 0 ? enumType.name : constants[0].name);
				}
			case ResponseValue(_) | ResponseRenderedContent | ResponseUrl | ResponseRecord(_) | ResponseList(_):
				PluginErrors.WordPressHxDefect.fail(subject + " has a type that a query string cannot carry", position);
		};
	}

	/**
		The value of a decimal `Int` literal, such as `20` or `-1`, within the
		32-bit range; null for any other expression. The parser writes `-1`
		as one literal, `CInt("-1")`.
	**/
	static function intLiteral(expression:Expr):Null<Int> {
		return switch expression.expr {
			case EConst(CInt(text, null)): decimalInt(text);
			case EUnop(OpNeg, false, {expr: EConst(CInt(text, null))}) if (!StringTools.startsWith(text, "-")): decimalInt("-" + text);
			case _: null;
		};
	}

	/** A decimal integer without leading zeros, such as `-20`, within -2147483648 to 2147483647; null for other text, such as `0x10`. */
	static function decimalInt(text:String):Null<Int> {
		if (!~/^-?(?:0|[1-9][0-9]{0,9})$/.match(text) || text == "-0") {
			return null;
		}
		final magnitude = Std.parseFloat(text);
		if (magnitude > 2147483647.0 || magnitude < -2147483648.0) {
			return null;
		}
		return text == "-2147483648" ? -2147483647 - 1 : Std.parseInt(text);
	}

	/**
		The constant that an expression names: `Dark`, or `Shade.Dark`,
		`pack.Shade.Dark` or `pack.Module.Shade.Dark` for the abstract
		`pack.Shade` declared in `pack.Module`; null otherwise.
	**/
	static function constantName(expression:Expr, enumType:AbstractType):Null<String> {
		final paths = [
			enumType.name,
			enumType.pack.concat([enumType.name]).join("."),
			enumType.module + "." + enumType.name
		];
		return switch expression.expr {
			case EConst(CIdent(name)): name;
			case EField(owner, name, _) if (paths.indexOf(ExprTools.toString(owner)) >= 0): name;
			case _: null;
		};
	}

	/** Whether a type is a record: an anonymous structure, through typedefs and `Null`. */
	static function isRecordType(type:Type):Bool {
		return switch Context.follow(type) {
			case TAnonymous(_): true;
			case _: false;
		};
	}

	/**
		The fields of a route handler's `body` parameter: a required,
		non-null record whose fields hold the JSON shapes of an answer
		(`responseType`). A field of the record itself may be optional
		(`?name` or `@:optional`), and its type is then `Null<T>` of the
		value type; a field inside it may not. `parameter` names the
		parameter in reports, such as "`Rest.post` handler `Todos.create`
		parameter `body`".
	**/
	static function bodyFields(argument:{name:String, opt:Bool, t:Type}, role:String, parameter:String, handler:String,
			position:Position):Array<PluginBodyField> {
		if (argument.opt) {
			PluginErrors.OptionalParameter.fail(parameter + " is optional, but the generated PHP always passes the decoded body", argument.name, position);
		}
		final shown = PluginError.typeText(argument.t);
		var type = argument.t;
		final stack:Array<String> = [];
		while (true) {
			switch type {
				case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
					PluginErrors.NullableValue.fail(parameter
						+ " has type `"
						+ shown
						+ "`, which may be null, but the generated PHP always passes the decoded body", shown,
						PluginError.typeText(inner), position);
				case TMono(reference) if (reference.get() == null):
					PluginErrors.TypeNotKnown.fail(noWrittenType(parameter), handler, position);
				case TMono(reference):
					type = reference.get();
				case TLazy(resolve):
					type = resolve();
				case TType(definition, _):
					final name = PluginError.typeText(type);
					if (stack.indexOf(name) >= 0 || stack.length >= MAX_TYPEDEF_DEPTH) {
						PluginErrors.TypeContainsItself.fail(parameter + " has the type `" + name + "`, which contains itself",
							definition.get().pack.concat([definition.get().name]).join("."), position);
					}
					stack.push(name);
					type = Context.follow(type, true);
				case TAnonymous(anonymous):
					return bodyRecord(anonymous.get().fields.copy(), role, parameter, handler, position, stack);
				case _:
					final example = switch Context.follow(type) {
						case TInst(reference, [_]) if (reference.get().pack.length == 0 && reference.get().name == "Array"): "{final items:" + shown + ";}";
						case _: "{final value:" + shown + ";}";
					};
					PluginErrors.BodyNotRecord.fail(parameter + " has type `" + shown + "`, not a record", handler, example, position);
			}
		}
	}

	/** The fields of a body record in declaration order (`fieldOrder`): each a plain field, optional or not, of an answer's JSON shape. */
	static function bodyRecord(fields:Array<ClassField>, role:String, parameter:String, handler:String, position:Position,
			stack:Array<String>):Array<PluginBodyField> {
		if (fields.length == 0) {
			PluginErrors.EmptyRecordParameter.fail(parameter + " is a record without fields, so the request could send nothing in it", BODY_PARAMETER,
				position);
		}
		sortFields(fields);
		final body:Array<PluginBodyField> = [];
		for (field in fields) {
			final place = "body field `" + field.name + "`";
			switch field.kind {
				case FVar(AccNormal, _):
				case _:
					PluginErrors.FieldNotPlain.fail(role + " " + place + " is a property or a method, not a plain field", field.name, position);
			}
			bodyFieldDefault(field, role + " " + place, position);
			final optional = field.meta.has(":optional");
			final type = optional ? withoutNull(field.type) : field.type;
			body.push({name: field.name, type: responseType(type, role, handler, place, position, true, null, stack), optional: optional});
		}
		return body;
	}

	/**
		Refuse a `@:default` on a field of a JSON body, at any depth: only a
		query field reads its default. A body field that the request leaves
		out is missing (400), or null when it is optional. `subject` names the
		field in the report.
	**/
	static function bodyFieldDefault(field:ClassField, subject:String, position:Position):Void {
		for (entry in field.meta.extract("default")) {
			final values = [for (parameter in entry.params) ExprTools.toString(parameter)].join(", ");
			PluginErrors.BodyFieldDefault.fail(subject
				+ " has `@default("
				+ PluginError.quote(values)
				+
				")`, but only a query field has a default, written `@:default`: a body field that the request leaves out is missing, or null when it is written `?"
				+ field.name
				+ "`",
				field.name, position);
		}
		if (field.meta.has(":default")) {
			PluginErrors.BodyFieldDefault.fail(subject
				+ " has a `@:default`, but only a query field has one: a body field that the request leaves out is missing, or null when it is written `?"
				+ field.name
				+ "`",
				field.name, position);
		}
	}

	/** The type inside one `Null<T>` of an optional field, which Haxe gives every `?` field; any other type as it is. */
	static function withoutNull(type:Type):Type {
		return switch type {
			case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"): inner;
			case TMono(reference) if (reference.get() != null): withoutNull(reference.get());
			case TLazy(resolve): withoutNull(resolve());
			case _: type;
		};
	}

	/** The types that a route path value has, for a fix. */
	static inline final PATH_VALUE_TYPES = "`Int` or `String`";

	/**
		A route path carries text, so a handler parameter is a non-null `Int`
		or `String`. `parameter` names it in reports; `handler` is the
		handler's name.
	**/
	static function pathParameterType(type:Type, parameter:String, handler:String, position:Position):PluginHookValue {
		return switch type {
			case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				PluginErrors.NullableValue.fail(parameter + " has type `" + PluginError.typeText(type) + "`, which may be null", PluginError.typeText(type),
					PluginError.typeText(inner), position);
			case TMono(reference):
				final bound = reference.get();
				bound == null ? PluginErrors.TypeNotKnown.fail(parameter + " has no written type", handler,
					position) : pathParameterType(bound, parameter, handler, position);
			case TLazy(resolve):
				pathParameterType(resolve(), parameter, handler, position);
			case TType(_, _):
				pathParameterType(Context.follow(type, true), parameter, handler, position);
			case TInst(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "String"):
				HookString;
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Int"):
				HookInt;
			case _:
				PluginErrors.UnsupportedValueType.fail(parameter + " has type `" + PluginError.typeText(type) + "`, which a route path cannot carry",
					PluginError.typeText(type), PATH_VALUE_TYPES, position);
		};
	}

	/**
		What a route handler returns, and whether it may return null: a
		handler that returns `Null<Record>` answers 404 for null. `role`
		names the handler in reports, such as "`Rest.get` handler
		`Todos.show`", and `handler` is its name.
	**/
	static function routeResult(result:Type, role:String, handler:String, position:Position, ?shownResult:String,
			?visiting:Array<String>):{response:PluginResponse, nullable:Bool} {
		// Messages show the return type as written, such as Null<Int>.
		final written = shownResult == null ? PluginError.typeText(result) : shownResult;
		// The typedefs followed so far, for the recursive-type check of responseType.
		final stack = visiting == null ? [] : visiting;
		return switch result {
			case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				final response = handlerResponse(inner, role, handler, position, written, true, stack);
				switch response {
					case ResponseRecord(_):
					case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseRenderedContent | ResponseUrl | ResponseList(_):
						PluginErrors.NullableValue.fail(role + " returns `" + written + "`, but only a record may be null, which answers 404", written,
							PluginError.typeText(inner), position);
				}
				{response: response, nullable: true};
			case TMono(reference) if (reference.get() != null):
				routeResult(reference.get(), role, handler, position, written, stack);
			case TLazy(resolve):
				routeResult(resolve(), role, handler, position, written, stack);
			case TType(_, _):
				routeResult(Context.follow(result, true), role, handler, position, written, stack.concat([PluginError.typeText(result)]));
			case _:
				{response: handlerResponse(result, role, handler, position, written, false, stack), nullable: false};
		};
	}

	/**
		What a route handler returns: a record or an Array, which WordPress
		sends as a JSON object or array. `written` is its type as written, and
		`nullable` whether it is `Null` of `result`.
	**/
	static function handlerResponse(result:Type, role:String, handler:String, position:Position, written:String, nullable:Bool,
			stack:Array<String>):PluginResponse {
		final response = responseType(result, role, handler, null, position, false, written, stack);
		return switch response {
			case ResponseRecord(_) | ResponseList(_):
				response;
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseRenderedContent | ResponseUrl:
				// A record with one field named after the method, which holds the value.
				final field = "{" + handler.substr(handler.lastIndexOf(".") + 1) + ":" + PluginError.typeText(result) + "}";
				PluginErrors.ResultNotRecordOrArray.fail(role + " returns `" + written + "`, not a record or an `Array`", handler,
					nullable ? "Null<" + field + ">" : field, position);
		};
	}

	/** The type of `Posts.renderedContent`: text in a route's answer, and `ResponseRenderedContent` in a loader's result. */
	static inline final RENDERED_CONTENT = "wordpresshx.api.RenderedContent";

	/** The type of a link in markup, which a loader's record may hold: the generated adapter checks each one. */
	static inline final VALIDATED_URL = "wordpress.hx.output.ValidatedUrl";

	/** A post's date: its text in UTC, in a route's answer and in a loader's result. */
	static inline final POST_DATE = "wordpresshx.api.PostDate";

	/** The value types that a route's answer holds, for a fix. */
	static inline final ANSWER_TYPES = "`String`, `Int`, `Bool`, an enum abstract over `String` or `Int`, a record or an `Array`";

	/**
		The JSON value of one type in a route response, or in a route's JSON
		body when `body` is true. `place` names it in messages, such as
		"response field `posts` item" or "body field `tags` item", and is null
		for the handler's whole result. Records keep their fields in
		declaration order; an enum abstract over `String` or `Int` is sent as
		its value, which must be one of its constants. Hook arguments and
		path values never take this route, so they stay `String`, `Int`, and
		`Bool`.
	**/
	static function responseType(type:Type, role:String, handler:String, place:Null<String>, position:Position, body:Bool, ?written:String,
			?visiting:Array<String>):PluginResponse {
		// The typedefs being expanded, outermost first: a typedef that contains
		// itself would expand without end.
		final stack = visiting == null ? [] : visiting;
		final shown = written == null ? PluginError.typeText(type) : written;
		final subject = place == null ? role + " returns `" + shown + "`" : role
			+ " "
			+ place
			+ " has type `"
			+ PluginError.typeText(type)
			+ "`";
		return switch type {
			case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				// The handler's own Null was taken off by routeResult, so a Null at the top is a second one.
				place == null ? PluginErrors.NullableValue.fail(subject + ", which is nullable twice", shown, PluginError.typeText(type),
					position) : PluginErrors.NullableValue.fail(subject + ", which may be null", PluginError.typeText(type), PluginError.typeText(inner),
						position);
			case TMono(reference) if (reference.get() == null):
				PluginErrors.TypeNotKnown.fail(noWrittenType(subject), handler, position);
			case TMono(reference):
				responseType(reference.get(), role, handler, place, position, body, written, stack);
			case TLazy(resolve):
				responseType(resolve(), role, handler, place, position, body, written, stack);
			case TType(definition, _):
				// The applied type, such as Box<Box<Int>>: a generic typedef may hold itself with other parameters.
				final name = PluginError.typeText(type);
				final declared = definition.get().pack.concat([definition.get().name]).join(".");
				if (stack.length >= MAX_TYPEDEF_DEPTH) {
					// The place repeats one step per typedef, so only its start is shown.
					PluginErrors.TypeContainsItself.fail(role + (body ? " takes" : " answers") + (place == null ? "" : ", at " + shortPlace(place) + ",")
						+ " typedefs nested more than " + MAX_TYPEDEF_DEPTH + " deep",
						declared, position);
				}
				if (stack.indexOf(name) >= 0) {
					PluginErrors.TypeContainsItself.fail(role + (body ? " takes " : " answers ") + [
						for (entry in stack.slice(stack.indexOf(name)).concat([name]))
							"`" + entry + "`"
					].join(", which contains ") + (place == null ? "" : " at " + place), declared, position);
				}
				responseType(Context.follow(type, true), role, handler, place, position, body, written, stack.concat([name]));
			case TInst(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "String"):
				ResponseValue(HookString);
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Int"):
				ResponseValue(HookInt);
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Bool"):
				ResponseValue(HookBool);
			case TAbstract(reference, []) if (reference.get().meta.has(":enum")):
				final enumType = reference.get();
				final over = PluginError.typeText(enumType.type);
				final abstractName = enumType.pack.concat([enumType.name]).join(".");
				final value = responseType(enumType.type, role, handler, place, position, body, null, stack);
				switch value {
					case ResponseValue(HookString) | ResponseValue(HookInt):
					case _:
						PluginErrors.EnumAbstractUnderlyingType.fail(subject + ", an enum abstract over `" + over + "`", abstractName, position);
				}
				// The generated PHP answers 500 for a value that is none of the constants, so
				// a type that admits any value of its underlying type is refused here.
				for (conversion in enumType.from) {
					if (conversion.field == null) {
						final from = PluginError.typeText(conversion.t);
						PluginErrors.EnumAbstractFromUnderlying.fail(subject + ", an enum abstract that converts `from " + from
							+ "`, so it can hold a value that is none of its constants", from,
							abstractName, position);
					}
				}
				switch value {
					case ResponseValue(HookString):
						ResponseStringEnum(enumConstants(enumType, constantString, subject, position));
					case _:
						ResponseIntEnum(enumConstants(enumType, constantInt, subject, position));
				}
			case TAbstract(_.get() => {module: RENDERED_CONTENT | POST_DATE}, []) if (!body):
				ResponseValue(HookString);
			case TInst(reference, [item]) if (reference.get().pack.length == 0 && reference.get().name == "Array"):
				ResponseList(responseType(item, role, handler, place == null ? "response item" : place + " item", position, body, null, stack));
			case TAnonymous(anonymous):
				ResponseRecord(responseFields(anonymous.get().fields.copy(), role, handler, place, position, body, stack));
			case _ if (place == null):
				// The whole answer is one value of a type that no answer holds: a record of one `String` field named after the method.
				final field = "{" + handler.substr(handler.lastIndexOf(".") + 1) + ":String}";
				PluginErrors.ResultNotRecordOrArray.fail(role + " returns `" + shown + "`, not a record or an `Array`", handler,
					StringTools.startsWith(shown, "Null<") ? "Null<" + field + ">" : field, position);
			case _:
				PluginErrors.UnsupportedValueType.fail(subject + (body ? ", which a JSON body cannot carry" : ", which a route's answer cannot hold"),
					PluginError.typeText(type), ANSWER_TYPES, position);
		};
	}

	/**
		The values of an enum abstract's constants, in declaration order and
		each once, which the generated PHP compares each answered value with.
		`subject` names the abstract in reports, such as "`Rest.get` handler
		`Todos.show` response field `tone` has type `Tone`".
	**/
	static function enumConstants<T>(enumType:AbstractType, literal:TypedExpr->Null<T>, subject:String, position:Position):Array<T> {
		final values:Array<T> = [];
		final abstractName = enumType.pack.concat([enumType.name]).join(".");
		for (field in ClosedSet.constantFields(enumType)) {
			final expression = field.expr();
			final value = expression == null ? null : literal(expression);
			if (value == null) {
				final example = "final "
					+ field.name
					+ " = "
					+ (PluginError.typeText(enumType.type) == "String" ? "\"" + field.name.toLowerCase() + "\"" : "1")
					+ ";";
				PluginErrors.EnumConstantNotLiteral.fail(subject + ", whose constant `" + field.name + "` has a value that is not a literal",
					abstractName + "." + field.name, example, position);
			}
			if (values.indexOf(value) < 0) {
				values.push(value);
			}
		}
		if (values.length == 0) {
			PluginErrors.EnumAbstractWithoutConstants.fail(subject + ", an enum abstract without constants", abstractName, position);
		}
		return values;
	}

	/**
		A loader's result, or a part of it, as the generated PHP rebuilds it
		for a markup function: the shapes of a REST answer (`responseType`),
		with messages about markup. The result comes from the private runtime,
		which stock Haxe compiles, where an unchecked conversion can turn any
		String into any abstract over String. So no abstract other than an
		enum abstract, `PostDate`, `RenderedContent` and `ValidatedUrl` may be
		in it: markup takes no date as text, and the generated adapter filters
		each `RenderedContent` that WordPress did not render in the same
		request, and checks each `ValidatedUrl`. Markup trusts `ServerMarkup`
		as escaped HTML, and would trust a loader's value just as much. Untrusted text, such as a post title, reaches
		markup as String, which server HXX escapes where it is written.
		`role` names the loader, or the markup function's parameter that takes
		the result when `parameter` is true, in a report; `callback` is the
		function whose types a fix asks the author to write.
	**/
	static function loaderValue(type:Type, role:String, callback:String, place:Null<String>, position:Position, parameter:Bool, ?written:String,
			?visiting:Array<String>):PluginResponse {
		final stack = visiting == null ? [] : visiting;
		final shown = written == null ? PluginError.typeText(type) : written;
		final subject = place == null ? role + (parameter ? " has type `" : " returns `") + shown + "`" : role
			+ " "
			+ place
			+ " has type `"
			+ PluginError.typeText(type)
			+ "`";
		return switch type {
			case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				final reason = parameter ? ", which may be null, but a loader's result is never null" : ", which may be null, but markup takes no `null`";
				PluginErrors.NullableValue.fail(subject + reason, PluginError.typeText(type), PluginError.typeText(inner), position);
			case TMono(reference) if (reference.get() == null):
				PluginErrors.TypeNotKnown.fail(noWrittenType(subject), callback, position);
			case TMono(reference):
				loaderValue(reference.get(), role, callback, place, position, parameter, written, stack);
			case TLazy(resolve):
				loaderValue(resolve(), role, callback, place, position, parameter, written, stack);
			case TType(definition, _):
				final name = PluginError.typeText(type);
				final declared = definition.get().pack.concat([definition.get().name]).join(".");
				if (stack.length >= MAX_TYPEDEF_DEPTH) {
					// The place repeats one step per typedef, so only its start is shown.
					PluginErrors.TypeContainsItself.fail(role + (parameter ? " takes" : " returns")
						+ (place == null ? "" : ", at " + shortPlace(place) + ",") + " typedefs nested more than " + MAX_TYPEDEF_DEPTH + " deep",
						declared, position);
				}
				if (stack.indexOf(name) >= 0) {
					PluginErrors.TypeContainsItself.fail(role + (parameter ? " takes " : " returns ") + [
						for (entry in stack.slice(stack.indexOf(name)).concat([name]))
							"`" + entry + "`"
					].join(", which contains ") + (place == null ? "" : " at " + place), declared, position);
				}
				loaderValue(Context.follow(type, true), role, callback, place, position, parameter, written, stack.concat([name]));
			case TInst(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "String"):
				ResponseValue(HookString);
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Int"):
				ResponseValue(HookInt);
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Bool"):
				ResponseValue(HookBool);
			case TAbstract(reference, []) if (reference.get().meta.has(":enum")):
				final enumType = reference.get();
				final over = PluginError.typeText(enumType.type);
				final abstractName = enumType.pack.concat([enumType.name]).join(".");
				final value = loaderValue(enumType.type, role, callback, place, position, parameter, null, stack);
				switch value {
					case ResponseValue(HookString) | ResponseValue(HookInt):
					case _:
						PluginErrors.EnumAbstractUnderlyingType.fail(subject + ", an enum abstract over `" + over + "`", abstractName, position);
				}
				for (conversion in enumType.from) {
					final from = PluginError.typeText(conversion.t);
					PluginErrors.EnumAbstractFromUnderlying.fail(subject + ", an enum abstract that converts `from " + from
						+ "`, so it can hold a value that is none of its constants", from,
						abstractName, position);
				}
				switch value {
					case ResponseValue(HookString):
						ResponseStringEnum(enumConstants(enumType, constantString, subject, position));
					case _:
						ResponseIntEnum(enumConstants(enumType, constantInt, subject, position));
				}
			case TAbstract(_.get() => {module: POST_DATE}, []):
				ResponseValue(HookString);
			case TAbstract(_.get() => {module: RENDERED_CONTENT}, []):
				ResponseRenderedContent;
			case TAbstract(_.get() => {module: VALIDATED_URL}, []):
				ResponseUrl;
			case TAbstract(reference, _) if (!reference.get().meta.has(":coreType")):
				final abstractType = reference.get();
				PluginErrors.TrustedTypeInLoaderResult.fail(subject + ", " + trustedReason(abstractType), PluginError.typeText(type),
					PluginError.typeText(abstractType.type), position);
			case TInst(reference, [item]) if (reference.get().pack.length == 0 && reference.get().name == "Array"):
				ResponseList(loaderValue(item, role, callback, place == null ? "item" : place + " item", position, parameter, null, stack));
			case TAnonymous(anonymous):
				ResponseRecord(loaderFields(anonymous.get().fields.copy(), role, callback, place, position, parameter, stack));
			case _:
				final choices = place == null ? "a record, an `Array` of records or `Array<String>`" : place == "item" ? "a record or `String`" : "`String`, `Int`, `Bool` or an enum abstract over `String` or `Int`";
				PluginErrors.UnsupportedValueType.fail(subject + ", which markup cannot take", PluginError.typeText(type), choices, position);
		};
	}

	/**
		Why markup would trust a value of this abstract from a loader's result
		without checking it again: stock Haxe can turn any value of its
		underlying type into it with an unchecked conversion.
	**/
	static function trustedReason(abstractType:AbstractType):String {
		return switch abstractType.pack.concat([abstractType.name]).join(".") {
			case "wordpress.hx.hxx.ServerMarkup": "which markup would print without escaping it again";
			case "wordpress.hx.output.KsesHtml": "which markup would trust as HTML for its KSES policy";
			case "wordpress.hx.hxx.BlockContent": "which markup would print as HTML that WordPress rendered, without escaping it";
			case "wordpress.hx.hxx.PostContent": "which markup would print as a post's content that WordPress rendered, without escaping it";
			case "wordpress.hx.hxx.TemplateTagHtml": "which markup would print as HTML that a WordPress template tag rendered, without escaping it";
			case _: "which markup would trust as `" + abstractType.name + "` without checking it";
		};
	}

	/** The fields of one record of a loader's result, in the order `responseFields` gives a REST answer's. */
	static function loaderFields(fields:Array<ClassField>, role:String, callback:String, place:Null<String>, position:Position, parameter:Bool,
			stack:Array<String>):Array<PluginResponseField> {
		if (fields.length == 0) {
			PluginErrors.EmptyRecord.fail((place == null ? role + (parameter ? " takes a record" : " returns a record") : role + " " + place + " is a record")
				+ " without fields, which gives markup nothing to read",
				position);
		}
		sortFields(fields);
		final result:Array<PluginResponseField> = [];
		for (field in fields) {
			final fieldPlace = (place == null ? "field `" : place + " field `") + field.name + "`";
			if (field.meta.has(":optional")) {
				PluginErrors.OptionalField.fail(role + " " + fieldPlace + " is optional, but markup reads every field", field.name, position);
			}
			switch field.kind {
				case FVar(AccNormal, _):
				case _:
					PluginErrors.FieldNotPlain.fail(role + " " + fieldPlace + " is a property or a method, not a plain field", field.name, position);
			}
			result.push({name: field.name, type: loaderValue(field.type, role, callback, fieldPlace, position, parameter, null, stack)});
		}
		return result;
	}

	/**
		The fields of one record of a route response, or of a record inside a
		route's JSON body when `body` is true, in declaration order
		(`sortFields`). WordPress encodes the generated PHP array as a JSON
		object.
	**/
	static function responseFields(fields:Array<ClassField>, role:String, handler:String, place:Null<String>, position:Position, body:Bool,
			stack:Array<String>):Array<PluginResponseField> {
		if (fields.length == 0) {
			PluginErrors.EmptyRecord.fail((place == null ? role + " returns a record" : role + " " + place + " is a record")
				+ (body ? " without fields, so the request could send nothing in it" : " without fields, which WordPress would send as `[]`, not as an object"),
				position);
		}
		sortFields(fields);
		final response:Array<PluginResponseField> = [];
		for (field in fields) {
			final fieldPlace = (place == null ? "response field `" : place + " field `") + field.name + "`";
			if (field.meta.has(":optional")) {
				final reason = body ? " is optional, but only a field of `body` itself may be optional" : " is optional, but the route always sends every field";
				PluginErrors.OptionalField.fail(role + " " + fieldPlace + reason, field.name, position);
			}
			switch field.kind {
				case FVar(AccNormal, _):
				case _:
					PluginErrors.FieldNotPlain.fail(role + " " + fieldPlace + " is a property or a method, not a plain field", field.name, position);
			}
			if (body) {
				bodyFieldDefault(field, role + " " + fieldPlace, position);
			}
			final settingsClass = classPath(field.type);
			if (!body && settingsClass != null && Lambda.exists(declaredPages, page -> page.className == settingsClass)) {
				PluginErrors.SettingsInAnswer.fail(role + " " + fieldPlace + " is the settings class `" + settingsClass
					+ "`, which the route would send to anyone it answers", field.name,
					position);
			}
			response.push({name: field.name, type: responseType(field.type, role, handler, fieldPlace, position, body, null, stack)});
		}
		return response;
	}

	/**
		Put a record's fields in declaration order within a file. Fields
		from several files, as in `{> Post, final score:Int;}`, are ordered by
		the file's path inside its class path, such as
		`wordpresshx/api/Post.hx`, which does not depend on where the project
		or the SDK sits on the machine.
	**/
	static function sortFields(fields:Array<ClassField>):Void {
		final keys = [
			for (field in fields)
				field.name => moduleKey(Context.getPosInfos(field.pos).file)
		];
		fields.sort((left, right) -> {
			final leftKey = keys.get(left.name);
			final rightKey = keys.get(right.name);
			return leftKey != rightKey ? (leftKey < rightKey ? -1 : 1) : Context.getPosInfos(left.pos).min - Context.getPosInfos(right.pos).min;
		});
	}

	/**
		Resolve a named public static method of the main class of a module in
		a project source root. `role` names the callback in a report, such as
		"`Hook.filter` callback"; `label` is the older name that
		requireProjectSource reports. Only the server compiles resolve
		callbacks, so a stand-in class here is one of the editor package.
	**/
	static function staticMethod(expression:Expr, role:String):StaticMethod {
		final typed = Context.typeExpr(expression);
		return switch unwrap(typed).expr {
			case TField(_, FStatic(ownerReference, fieldReference)):
				final owner = ownerReference.get();
				final field = fieldReference.get();
				final className = owner.pack.concat([owner.name]).join(".");
				final display = className + "." + field.name;
				final subject = role + " `" + display + "`";
				final unnamed = ", so the generated PHP cannot call it by its name";
				final stub = stubModule(owner);
				if (stub != null) {
					final editor = Lambda.find(stubbedPackages, pack -> StringTools.startsWith(stub, pack + ".")) ?? owner.pack.join(".");
					PluginErrors.CallbackInEditorPackage.fail(subject + " is in the editor package `" + editor + "`, which runs in the browser", display,
						editor, expression.pos);
				}
				if (owner.isPrivate) {
					PluginErrors.CallbackModifier.fail(subject + " is in the `private` class `" + owner.name + "`" + unnamed, "private", owner.name,
						expression.pos);
				}
				if (owner.module != className) {
					final problem = subject + " is in `" + owner.name + "`, which is not the main class of its module `" + owner.module + "`";
					PluginErrors.CallbackClassNotMain.fail(problem, owner.name, owner.name + ".hx", expression.pos);
				}
				if (owner.isExtern) {
					PluginErrors.CallbackNotStaticMethod.fail(subject + " is a method of the `extern` class `" + className + "`, which has no Haxe body",
						expression.pos);
				}
				if (owner.params.length != 0) {
					final problem = subject + " is in `" + className + "`, which has the type parameters `" + typeParameters(owner.params) + "`";
					PluginErrors.CallbackTypeParameters.fail(problem, className, expression.pos);
				}
				if (owner.meta.has(":native")) {
					PluginErrors.CallbackModifier.fail(subject + " is in `" + className + "`, which has `@:native`" + unnamed, "@:native", className,
						expression.pos);
				}
				if (!field.isPublic) {
					PluginErrors.CallbackNotPublic.fail(subject + " is not `public`", field.name, expression.pos);
				}
				if (field.params.length != 0) {
					PluginErrors.CallbackTypeParameters.fail(subject + " has the type parameters `" + typeParameters(field.params) + "`", display,
						expression.pos);
				}
				if (field.meta.has(":native")) {
					PluginErrors.CallbackModifier.fail(subject + " has `@:native`" + unnamed, "@:native", display, expression.pos);
				}
				switch methodModifier(field) {
					case null:
					case "var":
						PluginErrors.CallbackNotStaticMethod.fail(subject + " is a variable, not a method", expression.pos);
					case modifier:
						PluginErrors.CallbackModifier.fail(subject + " is `" + modifier + "`" + unnamed, modifier, display, expression.pos);
				}
				final location = sourceLocation(field.pos);
				requireProjectSource(location.path, subject, display, expression.pos);
				final methodName = field.name;
				if (PhpTargetRules.reservedAdapterMethod(methodName)) {
					final magic = StringTools.startsWith(methodName, "__");
					final rule = magic ? "has a name that starts with `__`, which PHP keeps for its magic methods" : "has the name of a method that the generated PHP declares itself";
					PluginErrors.MethodNameTaken.fail(subject + " " + rule, display, renamedMethod(methodName), expression.pos);
				}
				final signature = switch Context.follow(field.type) {
					case TFun(arguments, result): {arguments: arguments, result: result};
					case _: PluginErrors.WordPressHxDefect.fail(subject + " has the type `" + PluginError.typeText(field.type) + "`, not a function type",
							expression.pos);
				};
				{
					className: className,
					methodName: methodName,
					display: display,
					arguments: signature.arguments,
					result: signature.result,
					location: location
				};
			case TFunction(_):
				final written = PluginError.quote(ExprTools.toString(expression));
				PluginErrors.CallbackNotStaticMethod.fail(role + " is the anonymous function `" + written
					+ "`, which has no name that the generated PHP can call", expression.pos);
			case _:
				final written = PluginError.quote(ExprTools.toString(expression));
				PluginErrors.CallbackNotStaticMethod.fail(role + " `" + written + "` is not the name of a static method", expression.pos);
		};
	}

	/** Type parameters as written in a declaration, such as `<T, U>`. */
	static function typeParameters(params:Array<TypeParameter>):String {
		return "<" + [for (param in params) param.name].join(", ") + ">";
	}

	/**
		The contract of a registration's hook reference: a field of `Hooks`,
		whose contract is reviewed, or a static field that `Hook.declareAction`
		or `Hook.declareFilter` initializes, whose contract is checked again
		here, so a reference made another way gets the same checks.
	**/
	static function hookContract(expression:Expr, isFilter:Bool, label:String):HookContract {
		final saved = savedHookContract(expression);
		if (saved != null) {
			return saved;
		}
		final typed = Context.typeExpr(expression);
		final written = PluginError.quote(ExprTools.toString(expression));
		final source = switch unwrap(typed).expr {
			case TField(_, FStatic(owner, field)): reviewedAlias(owner.get(), field.get());
			case _:
				PluginErrors.NotHookReference.fail("`" + label + "` names its hook with `" + written + "`, not with a hook field", written,
					hookFieldFor(expression, isFilter), expression.pos);
		};
		final reference = fieldReference(source.field);
		if (reference == null) {
			final type = PluginError.typeText(source.field.type);
			PluginErrors.NotHookReference.fail("`" + label + "` names its hook with `" + written + "`, of type `" + type
				+ "`, not an `ActionHook` or `FilterHook` field", written,
				hookFieldFor(expression, isFilter), expression.pos);
		}
		if (isApiType(source.owner.module, source.owner.name, "Hooks")) {
			return reviewedContract(reference, source.field);
		}
		// The field as written: the static fields of an abstract, such as `CoreHooks`, belong to its implementation class.
		final owner = publicClass(source.owner);
		final declaration = owner.pack.concat([owner.name, source.field.name]).join(".");
		return declaredContract(reference.isFilter, reference.name, reference.callbackType, declaration, expression.pos, expression.pos);
	}

	/**
		What to name a hook with in place of `expression`, for a fix: for a
		literal hook name, its field of `Hooks` or `CoreHooks`, or a field that
		declares it; else a hook field.
	**/
	static function hookFieldFor(expression:Expr, isFilter:Bool):String {
		final declare = isFilter ? "Hook.declareFilter" : "Hook.declareAction";
		final example = isFilter ? "CoreHooks.theContent" : "CoreHooks.savePost";
		final name = switch expression.expr {
			case EConst(CString(value, _)): value;
			case _: return "a hook field, such as `" + example + "` or a field that `" + declare + "` initializes";
		};
		final reviewed = reviewedField(name);
		if (reviewed != null) {
			return "`Hooks." + reviewed + "`";
		}
		final core = PluginPlanRules.validHookName(name) ? coreHook(name) : null;
		final generated = core == null ? null : core.field;
		final declaration = declare + "(\"" + PluginError.quote(name) + "\")";
		return generated != null ? "`CoreHooks." + generated + "`" : "a field that `" + declaration + "` initializes";
	}

	/**
		`CoreHooks.theTitle` is initialized with `Hooks.theTitle`: a field of
		`CoreHooks` that names a field of `Hooks` stands for that reviewed field.
	**/
	static function reviewedAlias(owner:ClassType, field:ClassField):{owner:ClassType, field:ClassField} {
		final initializer = owner.module == "wordpresshx.CoreHooks" ? field.expr() : null;
		return switch initializer == null ? null : unwrap(initializer).expr {
			case TField(_, FStatic(target, targetField)) if (isApiType(target.get().module, target.get().name, "Hooks")):
				{owner: target.get(), field: targetField.get()};
			case _: {owner: owner, field: field};
		};
	}

	/** The hook one static field refers to, or null for a field that is not a hook reference. */
	static function fieldReference(field:ClassField):Null<HookReference> {
		final reference = switch Context.follow(field.type) {
			case TAbstract(abstractType, [callbackType]): {abstractType: abstractType.get(), callbackType: callbackType};
			case _: return null;
		};
		final isFilter = if (isApiType(reference.abstractType.module, reference.abstractType.name, "FilterHook")) {
			true;
		} else if (isApiType(reference.abstractType.module, reference.abstractType.name, "ActionHook")) {
			false;
		} else {
			return null;
		};
		final declare = isFilter ? "Hook.declareFilter" : "Hook.declareAction";
		final example = declare + "(\"" + (isFilter ? "woocommerce_get_price_html" : "woocommerce_payment_complete") + "\")";
		final initializer = field.expr();
		if (initializer == null) {
			PluginErrors.HookFieldNotDeclared.fail("Hook field `" + field.name + "` has no initializer that wphx can read while it builds", field.name,
				example, field.pos);
		}
		// The hook name is the literal argument of the hook type's own
		// constructor, which `Hooks` and `Hook.declareAction`/`declareFilter`
		// call. A call to any other function could return a reference to
		// another hook than the literal it was given.
		final name = switch unwrap(initializer).expr {
			case TCall({expr: TField(_, FStatic(owner, constructor))}, [{expr: TConst(TString(value))}])
				if (constructor.get().name == "_new" && isHookConstructor(owner.get())):
				value;
			case _:
				final problem = "Hook field `"
					+ field.name
					+ "` is not initialized with `"
					+ declare
					+ "` and a literal hook name, so its hook is not known while wphx builds";
				PluginErrors.HookFieldNotDeclared.fail(problem, field.name, example, field.pos);
		};
		return {name: name, isFilter: isFilter, callbackType: reference.callbackType};
	}

	/** Whether a class is the implementation of `ActionHook` or `FilterHook`, which holds their constructor. */
	static function isHookConstructor(owner:ClassType):Bool {
		return switch owner.kind {
			case KAbstractImpl(reference): isApiType(reference.get().module, reference.get().name,
					"ActionHook") || isApiType(reference.get().module, reference.get().name, "FilterHook");
			case _: false;
		};
	}

	/** The contract one field of `Hooks` declares; WordPressHx reviewed it against the WordPress source. */
	static function reviewedContract(reference:HookReference, field:ClassField):HookContract {
		return switch Context.follow(reference.callbackType) {
			case TFun(arguments, result): {
					name: reference.name,
					isFilter: reference.isFilter,
					arguments: [for (argument in arguments) {name: argument.name, t: argument.t}],
					result: result,
					declaration: null
				};
			case _: PluginErrors.WordPressHxDefect.fail("The reviewed hook field `Hooks." + field.name + "` has no function type as its contract", field.pos);
		};
	}

	/**
		`Hook.declareAction` and `Hook.declareFilter`: check the contract that
		the type of the initialized field gives, and make the hook reference.
	**/
	public static function declareHook(isFilter:Bool, name:Expr):Expr {
		if (isDisplayRequest()) {
			return
				isFilter ? macro @:privateAccess new wordpresshx.WordPress.FilterHook($name) : macro @:privateAccess new wordpresshx.WordPress.ActionHook($name);
		}
		final label = isFilter ? "Hook.declareFilter" : "Hook.declareAction";
		final other = isFilter ? "Hook.declareAction" : "Hook.declareFilter";
		final position = Context.currentPos();
		final example = label + "(\"" + (isFilter ? "woocommerce_get_price_html" : "woocommerce_payment_complete") + "\")";
		final hookName = switch name.expr {
			case EConst(CString(value, _)): value;
			case _:
				final written = PluginError.quote(ExprTools.toString(name));
				PluginErrors.NotStringLiteral.fatal("`" + label + "` hook name is `" + written + "`, not a string literal", example, name.pos);
		};
		final expected = Context.getExpectedType();
		final callbackType = switch expected == null ? null : Context.follow(expected) {
			case TAbstract(reference, [callback]) if (isApiType(reference.get().module, reference.get().name, isFilter ? "FilterHook" : "ActionHook")):
				callback;
			case TAbstract(reference, [_]) if (isApiType(reference.get().module, reference.get().name, isFilter ? "ActionHook" : "FilterHook")):
				PluginErrors.HookOtherKind.fatal("`" + label + "` initializes " + (isFilter ? "an `ActionHook`" : "a `FilterHook`") + " field", label, other,
					position);
			case _:
				final call = label + "(\"" + PluginError.quote(hookName) + "\")";
				final type = isFilter ? "a `FilterHook`" : "an `ActionHook`";
				PluginErrors.DeclarationWithoutContract.fatal("`" + call + "` initializes a field whose type is not " + type + " with the hook's contract",
					isFilter ? "FilterHook<(html:String) -> String>" : "ActionHook<(orderId:Int) -> Void>", position);
		};
		declaredContract(isFilter, hookName, callbackType, null, position, name.pos);
		return isFilter ? macro @:privateAccess new wordpresshx.WordPress.FilterHook($name) : macro @:privateAccess new wordpresshx.WordPress.ActionHook($name);
	}

	/**
		Check a contract that the project declares for a hook without a
		reviewed contract. The name uses the hook name alphabet, is not one of
		`PluginPlanRules.UNDECLARABLE_HOOKS`, is no WordPress hook with a `/`,
		`-` or `.` in its name, and is not reviewed in `Hooks`; each argument
		is a named, required String, Int, Bool, or HookPost; a filter
		passes its filtered value first, which is no HookPost, and returns its type; an action returns
		Void. `declaration` is the declaring field, when known. A broken rule
		ends the compile (`Context.fatalError`): the unfinished field would
		only add errors that point elsewhere.
	**/
	static function declaredContract(isFilter:Bool, name:String, callbackType:Type, declaration:Null<String>, position:Position,
			namePosition:Position):HookContract {
		final label = isFilter ? "Hook.declareFilter" : "Hook.declareAction";
		if (!PluginPlanRules.validHookName(name)) {
			final problem = "Hook name `" + PluginError.quote(name) + "` " + hookNameRule(name);
			final suggested = suggestedHookName(name);
			// Only the plugin that fires a hook can rename it.
			if (name.length > 0
				&& !StringTools.startsWith(suggested, PluginPlanRules.optionPrefix(Context.definedValue("wordpress-hx-project-id") ?? ""))) {
				PluginErrors.OtherHookName.fatal(problem + ", so a hook of another plugin with this name cannot be declared yet", PluginError.quote(name),
					namePosition);
			}
			PluginErrors.InvalidHookName.fatal(problem, suggested, namePosition);
		}
		if (PluginPlanRules.UNDECLARABLE_HOOKS.indexOf(name) >= 0) {
			final reason = "with which the generated PHP reports a mismatched call, so a callback on it would run inside its own report without end";
			PluginErrors.HookNotDeclarable.fatal("`" + name + "` fires inside `_doing_it_wrong()`, " + reason, name, namePosition);
		}
		if (~/[\/.-]/.match(name)) {
			// CoreHooks has no contract for them, and WordPress decides what each one passes.
			final pattern = builtByWordPress(name, PluginPlanRules.optionPrefix(Context.definedValue("wordpress-hx-project-id") ?? ""));
			if (coreHookIndex().separated.exists(name) || pattern != null) {
				PluginErrors.HookNotDeclarable.fatal("`"
					+ name
					+ "` cannot be declared: it is a hook of WordPress"
					+ (pattern == null ? "" : ", which fires it as `" + pattern + "`")
					+ ", and those with a `/`, `-` or `.` in the name have no contract",
					name, namePosition);
			}
		}
		final reviewed = reviewedField(name);
		if (reviewed != null) {
			final field = "Hooks." + reviewed;
			PluginErrors.ReviewedHookDeclared.fatal("`" + name + "` already has the contract `" + field + "`, which a declaration cannot replace", field,
				namePosition);
		}
		// A plugin may replace a generated contract with its own, with a warning;
		// it may not declare a filter whose value is never a String, Int or Bool,
		// nor a core hook as the other kind.
		final core = coreHook(name);
		final generatedField = core == null ? null : core.field;
		if (core != null && (generatedField == null || declaration != "wordpresshx.CoreHooks." + generatedField)) {
			final refusal = core.refusal;
			if (refusal != null) {
				PluginErrors.HookNotDeclarable.fatal("`" + name + "` cannot be declared: " + refusal, name, namePosition);
			}
			if (core.isFilter != isFilter) {
				final kind = core.isFilter ? "filter; an action would make `apply_filters` return `null`" : "action";
				PluginErrors.HookOtherKind.fatal("`" + label + "` declares `" + name + "`, which is a WordPress " + kind, label,
					core.isFilter ? "Hook.declareFilter" : "Hook.declareAction", namePosition);
			}
			final caution = core.caution;
			// Warn where the hook is declared, not again where the field is registered.
			if (declaration == null && generatedField != null) {
				final field = "CoreHooks." + generatedField;
				PluginErrors.ReplacesCoreContract.warn("`" + field + "` gives `" + name + "` the contract `" + core.signature
					+ "`, which this declaration replaces in the plugin", field,
					namePosition);
			} else if (declaration == null && caution != null) {
				// The override's reason is one sentence; the report adds its own period.
				final reason = StringTools.endsWith(caution, ".") ? caution.substr(0, caution.length - 1) : caution;
				PluginErrors.UncheckedCoreHook.warn("`" + name + "` has no contract in `CoreHooks`: " + reason, name, namePosition);
			}
		}
		final contract = "the `" + name + "` contract";
		final signature = switch Context.follow(callbackType) {
			case TFun(arguments, result): {arguments: arguments, result: result};
			case _: PluginErrors.ContractNotFunction.fatal("The `" + name + "` contract is `" + PluginError.typeText(callbackType) + "`, not a function type",
					isFilter ? "(html:String) -> String" : "(orderId:Int) -> Void", position);
		};
		final names = new Map<String, Bool>();
		for (index in 0...signature.arguments.length) {
			final argument = signature.arguments[index];
			if (argument.name.length == 0) {
				PluginErrors.ContractArgumentUnnamed.fatal("Argument " + (index + 1) + " of " + contract + " has no name",
					isFilter ? "(label:String, count:Int) -> String" : "(orderId:Int, paid:Bool) -> Void", position);
			}
			if (names.exists(argument.name)) {
				PluginErrors.ContractArgumentTwice.fatal("The `" + name + "` contract has two arguments named `" + argument.name + "`", argument.name,
					position);
			}
			names.set(argument.name, true);
			if (argument.opt) {
				final problem = "Argument `"
					+ argument.name
					+ "` of "
					+ contract
					+ " is optional, but a contract lists only the arguments that every call passes";
				PluginErrors.ContractArgumentOptional.fatal(problem, argument.name, position);
			}
			declaredValueType(argument.t, type -> "Argument `" + argument.name + "` of " + contract + " has type `" + type + "`",
				position, !isFilter || index > 0);
		}
		if (isFilter) {
			if (signature.arguments.length == 0) {
				final value = markupParameterType(signature.result) ?? HookString;
				final example = "(value:" + value + ") -> " + value;
				PluginErrors.FilterContractWithoutValue.fatal("The `" + name + "` contract takes no arguments, but a filter passes its filtered value first",
					example, position);
			}
			final filtered = signature.arguments[0];
			final filteredType = declaredValueType(filtered.t, type -> "Argument `" + filtered.name + "` of " + contract + " has type `" + type + "`",
				position);
			if (filteredType == HookWpPost) {
				PluginErrors.UnsupportedValueType.fatal("The `"
					+ name
					+ "` contract filters `"
					+ filtered.name
					+ ":HookPost`, but a callback cannot give a post back to WordPress", "HookPost",
					passedTypes(), position);
			}
			if (!exactly(signature.result, type -> markupParameterType(type) == filteredType)) {
				PluginErrors.ContractResultType.fatal("The `" + name + "` contract returns `" + PluginError.typeText(signature.result)
					+ "`, but a filter returns its first argument, `" + filtered.name + ":" + filteredType + "`",
					filteredType, position);
			}
		} else if (!isVoid(signature.result)) {
			PluginErrors.ContractResultType.fatal("The `" + name + "` contract returns `" + PluginError.typeText(signature.result)
				+ "`, but an action returns `Void`", "Void", position);
		}
		return {
			name: name,
			isFilter: isFilter,
			arguments: [for (argument in signature.arguments) {name: argument.name, t: argument.t}],
			result: signature.result,
			declaration: declaration
		};
	}

	/**
		The adapter value type of a declared contract's argument or result:
		`nativeType`, but ending the compile on a type it cannot pass.
		`mayBePost` is whether the report offers a `HookPost` in its place.
	**/
	static function declaredValueType(type:Type, has:String->String, position:Position, mayBePost:Bool = false):PluginHookValue {
		final value = exactly(type, candidate -> hookValueType(candidate) != null) ? hookValueType(type) : null;
		if (value != null) {
			return value;
		}
		if (isServerMarkup(type)) {
			return PluginErrors.MarkupParameter.fatal(has("ServerMarkup") + ", but any plugin can pass any string to a hook", position);
		}
		return PluginErrors.UnsupportedValueType.fatal(has(PluginError.typeText(type)) + ", which the generated PHP cannot pass", PluginError.typeText(type),
			passedTypes(mayBePost ? ["`HookPost`"] : null), position);
	}

	/**
		Which rule of `PluginPlanRules.validHookName` a hook name breaks: it
		is empty, it has a character outside the alphabet, of which the first
		is named, or it has a `/`, `-` or `.` that joins no two parts.
	**/
	static function hookNameRule(name:String):String {
		for (index in 0...name.length) {
			if (!PluginPlanRules.validHookCharacter(name.charAt(index))) {
				return "has `" + PluginError.quote(name.charAt(index)) + "`, which is not a lowercase letter, a digit, `_`, `/`, `-` or `.`";
			}
		}
		return name.length == 0 ? "is empty" : "starts or ends with a `/`, `-` or `.`, or has two of them in a row";
	}

	/**
		A valid hook name close to `name`: lowercase, with `_` for each other
		character and for a `/`, `-` or `.` that joins no two parts; the
		plugin's option prefix and `event` for an empty name.
	**/
	static function suggestedHookName(name:String):String {
		final lower = name.toLowerCase();
		var suggested = "";
		for (index in 0...lower.length) {
			final character = lower.charAt(index);
			final word = PluginPlanRules.validHookName(character);
			final joins = PluginPlanRules.validHookCharacter(character)
				&& index < lower.length - 1
				&& PluginPlanRules.validHookName(suggested);
			suggested += word || joins ? character : "_";
		}
		return suggested.length > 0 ? suggested : PluginPlanRules.optionPrefix(Context.definedValue("wordpress-hx-project-id") ?? "plugin") + "event";
	}

	/**
		`CoreHooks` as read once: its fields by name, the kind of each hook
		without a contract, the reasons of the filters it refuses or whose
		contract an override removes, and the file it came from. It has no
		initializer, so a compile server keeps it across requests on purpose.
		wphx writes the API's files once for a server and never changes their
		bytes, and a new server gets a new directory, so another file means
		another `CoreHooks`.
	**/
	static var coreIndex:Null<CoreHookIndex>;

	/**
		The names that WordPress 7.0 builds when it fires a hook, with `*` for
		each part that it fills in, such as `save_post_*`. The generator leaves
		out names that start with such a part (`*_template`): they fit names of
		any plugin.
	**/
	static function dynamicCoreHooks():Array<String> {
		return coreHookIndex().dynamicHooks;
	}

	/**
		The entry of `dynamicCoreHooks` that a hook name fits, or null. Of a
		name that starts with `prefix`, the plugin's own, it counts only when
		the entry has a fixed end, as `widget_*_instance`, or a fixed start that
		covers the prefix: the hook `save_post_product` of the plugin
		`save-post` is WordPress's `save_post_*`. A longer prefix, such as
		`user_role_editor_`, stays free although `user_*` fits it, because
		WordPress would need a user field that starts with the rest of the
		plugin's own slug.
	**/
	static function builtByWordPress(name:String, prefix:String):Null<String> {
		final own = StringTools.startsWith(name, prefix);
		for (pattern in dynamicCoreHooks()) {
			// The generator writes only the hook name alphabet and *, and never * first; of the alphabet only `.` has a meaning in an EReg.
			final parts = pattern.split("*");
			final specific = !own || parts[parts.length - 1] != "" || StringTools.startsWith(parts[0], prefix);
			if (specific && new EReg("^" + StringTools.replace(parts.join("*"), ".", "\\.").split("*").join(".+") + "$", "").match(name)) {
				return pattern;
			}
		}
		return null;
	}

	/** The lists and fields of `CoreHooks`, read once. */
	static function coreHookIndex():CoreHookIndex {
		// An abstract, for editor completion (CoreHooks.hx says why): its static fields are its implementation class's.
		final implementation = switch Context.getType("wordpresshx.CoreHooks") {
			case TAbstract(reference, _): reference.get().impl;
			case _: null;
		};
		final core = implementation == null ? PluginErrors.WordPressHxDefect.fail("`wordpresshx.CoreHooks` is not an abstract with static fields",
			Context.currentPos()) : implementation.get();
		final source = Context.getPosInfos(core.pos).file;
		final cached = coreIndex;
		return if (cached != null && cached.source == source) {
			cached;
		} else {
			final fields = new Map<String, ClassField>();
			final withoutContract = new Map<String, Bool>();
			final refused = new Map<String, String>();
			final overridden = new Map<String, String>();
			final dynamicHooks:Array<String> = [];
			final separated = new Map<String, Bool>();
			for (field in core.statics.get()) {
				fields.set(field.name, field);
				final reasons = field.name == "refusedFilters" ? refused : field.name == "overriddenFilters" ? overridden : null;
				final kinds = field.name == "filtersWithoutContract" || field.name == "actionsWithoutContract";
				final patterns = field.name == "dynamicHooks";
				final names = field.name == "separatedHooks";
				final initializer = reasons != null || kinds || patterns || names ? field.expr() : null;
				switch initializer == null ? null : initializer.expr {
					case TArrayDecl(entries):
						for (listed in entries) {
							switch listed.expr {
								case TConst(TString(value)) if (reasons != null):
									// "<hook>: <reason>"
									final colon = value.indexOf(": ");
									reasons.set(value.substr(0, colon), value.substr(colon + 2));
								case TConst(TString(value)) if (patterns):
									dynamicHooks.push(value);
								case TConst(TString(value)) if (names):
									separated.set(value, true);
								case TConst(TString(value)):
									withoutContract.set(value, field.name == "filtersWithoutContract");
								case _:
							}
						}
					case _:
				}
			}
			coreIndex = {
				source: source,
				fields: fields,
				withoutContract: withoutContract,
				refused: refused,
				overridden: overridden,
				dynamicHooks: dynamicHooks,
				separated: separated
			};
		};
	}

	/**
		What `CoreHooks` knows of a WordPress 7.0 hook: the field of its
		generated contract and its signature, or, for a hook without one, its
		kind and, for a filter, why: a value that is never a String, Int or Bool
		(`refusedFilters`, `refusal`) or an override (`overriddenFilters`,
		`caution`). Null for a name that WordPress 7.0 does not fire with a
		literal name. The generator names each field after its hook in camel
		case, and that field's initializer must name the hook itself.
	**/
	static function coreHook(name:String):Null<{
		field:Null<String>,
		signature:String,
		isFilter:Bool,
		refusal:Null<String>,
		caution:Null<String>
	}> {
		final index = coreHookIndex();
		final refusal = index.refused.get(name);
		final caution = index.overridden.get(name);
		if (refusal != null || caution != null) {
			return {
				field: null,
				signature: "",
				isFilter: true,
				refusal: refusal,
				caution: caution
			};
		}
		final withoutContract = index.withoutContract.get(name);
		if (withoutContract != null) {
			return {
				field: null,
				signature: "",
				isFilter: withoutContract,
				refusal: null,
				caution: null
			};
		}
		var lead = 0;
		while (lead < name.length && name.charAt(lead) == "_") {
			lead++;
		}
		final words = name.substr(lead).split("_");
		final field = index.fields.get(name.substr(0, lead)
			+ words[0]
			+ [for (word in words.slice(1)) word.charAt(0).toUpperCase() + word.substr(1)].join(""));
		final initializer = field == null ? null : field.expr();
		return switch initializer == null ? null : unwrap(initializer).expr {
			case TCall({expr: TField(_, FStatic(owner, constructor))}, [{expr: TConst(TString(value))}])
				if (value == name && constructor.get().name == "_new" && isHookConstructor(owner.get())):
				final callback = switch Context.follow(field.type) {
					case TAbstract(hook, [callback]): {
							isFilter: isApiType(hook.get().module, hook.get().name, "FilterHook"),
							type: Context.follow(callback)
						};
					case _: return null;
				};
				{
					field: field.name,
					signature: switch callback.type {
						case TFun(arguments, result):
							"(" + [
								for (argument in arguments)
									argument.name + ":" + PluginError.typeText(argument.t)
							].join(", ") + ") -> " + PluginError.typeText(result);
						case _: "";
					},
					isFilter: callback.isFilter,
					refusal: null,
					caution: null
				};
			case _: null;
		};
	}

	/** The `Hooks` field that reviews this hook, or null. */
	static function reviewedField(name:String):Null<String> {
		final hooks = switch Context.getType("wordpresshx.WordPress.Hooks") {
			case TInst(reference, _): reference.get();
			case _: return null;
		};
		for (field in hooks.statics.get()) {
			final reference = fieldReference(field);
			if (reference != null && reference.name == name) {
				return field.name;
			}
		}
		return null;
	}

	/**
		Two fields that declare one hook could give it two contracts, so the
		second one that a registration or a call of `fire` or `apply` uses is
		refused.
	**/
	static function requireOneDeclaration(name:String, declaration:String, position:Position):Void {
		final first = usedDeclarations.get(name);
		if (first == null) {
			usedDeclarations.set(name, declaration);
		} else if (first != declaration) {
			PluginErrors.HookDeclaredTwice.fail("`" + name + "` is declared twice, by `" + first + "` and `" + declaration + "`; one hook has one contract",
				first, declaration, position);
		}
	}

	/** Add a declared contract to the plan once. **/
	static function recordContract(contract:HookContract, declaration:String, position:Position):Void {
		requireOneDeclaration(contract.name, declaration, position);
		if (Lambda.exists(declaredContracts, existing -> existing.contract.hookName == contract.name)) {
			return;
		}
		declaredContracts.push({
			declaration: declaration,
			contract: {
				kind: contract.isFilter ? Filter : Action,
				hookName: contract.name,
				parameters: contract.layout != null ? contract.layout : [
					for (argument in contract.arguments)
						{
							name: argument.name,
							type: contractValue(nativeType(argument.t,
								type -> "Argument `" + argument.name + "` of the `" + contract.name + "` contract has type `" + type + "`", declaration,
								position),
								declaration, position)
						}
				]
			}
		});
	}

	/** A declared contract's argument type, which `nativeType` has narrowed to a value that a hook passes. */
	static function contractValue(type:PluginHookValue, declaration:String, position:Position):PluginContractValue {
		final value = PluginPlanRules.contractValue(type);
		if (value == null) {
			return PluginErrors.WordPressHxDefect.fail("the contract of `" + declaration + "` has an argument of type `" + type + "`", position);
		}
		return value;
	}

	/** Expand every `Hooks` contract into a data row with native type names. */
	public static function contractRows():Expr {
		final hooks = switch Context.getType("wordpresshx.WordPress.Hooks") {
			case TInst(reference, _): reference.get();
			case _: PluginErrors.WordPressHxDefect.fail("`wordpresshx.WordPress.Hooks` is not a class", Context.currentPos());
		};
		final rows:Array<Expr> = [];
		for (field in hooks.statics.get()) {
			final reference = fieldReference(field);
			if (reference == null) {
				continue;
			}
			final contract = reviewedContract(reference, field);
			final owner = "Hooks." + field.name;
			final parameters = [
				for (argument in contract.arguments)
					macro $v{
						contractType(argument.t, type -> "Argument `" + argument.name + "` of the `" + contract.name + "` contract has type `" + type + "`",
							owner, field.pos)
					}
			];
			final result:String = contract.isFilter ? nativeType(contract.result, type -> "The `" + contract.name + "` contract returns `" + type + "`",
				owner, field.pos) : HookVoid;
			rows.push(macro {
				name: $v{contract.name},
				kind: $v{contract.isFilter ? "filter" : "action"},
				parameters: $a{parameters},
				result: $v{result}
			});
		}
		return macro($a{rows} : Array<wordpresshx.WordPress.HookContractRow>);
	}

	/**
		A contract argument's native type name. Besides the adapter value types,
		a contract may pass an opaque WordPress object declared in this module,
		named by its `@:native` PHP class; callbacks cannot accept those yet.
	**/
	static function contractType(type:Type, has:String->String, owner:String, position:Position):String {
		return switch Context.follow(type, true) {
			case TInst(reference, []) if (reference.get().module == "wordpresshx.WordPress"
				&& reference.get().isExtern
				&& reference.get().meta.has(":native")):
				switch reference.get().meta.extract(":native")[0].params {
					case [{expr: EConst(CString(name, _))}]: name;
					case _: PluginErrors.WordPressHxDefect.fail(has(PluginError.typeText(type)) + ", whose `@:native` PHP class name is not a literal",
							position);
				}
			case _:
				nativeType(type, has, owner, position);
		};
	}

	static function staticCallback(expression:Expr, contract:HookContract, label:String):PluginHookCallback {
		final role = "`" + label + "` callback";
		final method = staticMethod(expression, role);
		final checked = checkParameters(method.arguments, contract, role, method.display, expression.pos, !isServerMarkup(method.result));
		final returnType = checkResult(method.result, contract, role, method.display, expression.pos, inMarkupPackage(method.className));
		final post = returnType == HookMarkup ? Lambda.find(checked.parameters, parameter -> parameter.type == HookWpPost) : null;
		if (post != null) {
			PluginErrors.HookPostInMarkup.fail(role
				+ " `"
				+ method.display
				+ "` returns `ServerMarkup` and takes `"
				+ post.name
				+ ":HookPost`, which only server code outside the markup package can take",
				post.name, method.display, expression.pos);
		}
		return {
			className: method.className,
			methodName: method.methodName,
			parameters: checked.parameters,
			settings: checked.settings,
			returnType: returnType,
			location: method.location
		};
	}

	/**
		The markup package, `<entry package>.markup`, that `wphx` compiles
		through reflaxe.php with server HXX into the plugin's public PHP; null
		when the build names none.
	**/
	static function markupPackage():Null<String> {
		final value = Context.definedValue("wordpress-hx-markup-package");
		return value == null || value.length == 0 ? null : value;
	}

	static function inMarkupPackage(className:String):Bool {
		final pack = markupPackage();
		return pack != null && StringTools.startsWith(className, pack + ".");
	}

	/** `wordpress.hx.hxx.ServerMarkup`, matched by path so the type need not be on the class path. */
	static function isServerMarkup(type:Type):Bool {
		return switch Context.follow(type) {
			case TAbstract(reference, []): reference.get().pack.join(".") == "wordpress.hx.hxx" && reference.get().name == "ServerMarkup";
			case _: false;
		};
	}

	static function isString(type:Type):Bool {
		return switch Context.follow(type) {
			case TInst(reference, []): reference.get().pack.length == 0 && reference.get().name == "String";
			case _: false;
		};
	}

	/**
		Prepare a stock Haxe compile of a project with a markup package: the
		project typing compile and the private callback compile.

		Those compiles do not run server HXX, so they type only the signatures
		of markup-package functions; `wphx` types and compiles their bodies
		through reflaxe.php separately. Code outside the markup package must
		not use it: in a stock compile it would get a copy without its body,
		and reflaxe.php's escaping guarantee would not hold for it.
	**/
	public static function markupLane():Void {
		final pack = markupPackage();
		if (pack == null) {
			return;
		}
		Compiler.addGlobalMetadata(pack, "@:build(wordpresshx.WordPress.markupSignatures())", true, true, false);
		Context.onAfterTyping(types -> checkMarkupBoundary(pack, types));
	}

	/**
		Check, inside the reflaxe.php compile of the markup package, every
		function that generated PHP calls: the hook callbacks the plugin plan
		wires to the package, the render function of each dynamic block, the
		intro of each settings page, and the message function of each admin
		notice in the package. The plan comes from the stock compile,
		which saw only signatures (and a project macro can rewrite it). The generated PHP
		returns or prints each function's result as is, so each must exist
		here as a public static method that returns exactly ServerMarkup and
		takes exactly the planned parameters.

		`wordpress-hx-markup-callbacks` lists hook callbacks as
		`<class>.<method>(<name>:<type>,...)`, where a type is `String`,
		`Int`, or `Bool`, or the class path of a settings class;
		`wordpress-hx-block-renders` lists render functions as
		`<block name>=<class>.<method>(...)`, where the parameters are the
		attributes record, typed with the block's attributes class, and then
		the settings classes the plan records for it;
		`wordpress-hx-settings-intros` lists
		intros as `<page slug>=<class>.<method>(<name>:<settings class>)`; and
		`wordpress-hx-notice-messages` lists notice message functions as
		`<class>.<method>(<name>:<settings class>,...)`; and
		`wordpress-hx-admin-bodies` lists the bodies of admin pages as
		`<page slug>=<class>.<method>(<name>:<settings class>,...)`.
		Entries are separated by `;`.

		Each render function also gets the block wrapper rule
		(`wordpresshx._internal.BlockWrapperRoot`): every return gives one
		element at the top of its markup, which the generated adapter gives
		core's block wrapper attributes, or `Markup.empty()`.
	**/
	public static function checkMarkupCallbacks():Void {
		checkPlannedContexts(false);
		final hooks = plannedMarkupFunctions("wordpress-hx-markup-callbacks", null, _ -> HookCaller, false);
		final renders = plannedMarkupFunctions("wordpress-hx-block-renders", PluginPlanRules.validBlockName, block -> BlockCaller(block), false);
		// A stock compile with markupLane (which defines the markup package) types only
		// placeholder bodies, and has no HXX parser; the rule needs the markup's syntax.
		for (render in (markupPackage() == null ? renders : [])) {
			switch render.caller {
				case BlockCaller(block):
					// The block name and the method are checked identifiers, so they need no escaping in the metadata.
					Compiler.addMetadata("@:build(wordpresshx._internal.BlockWrapperRoot.check(\"" + render.methodName + "\", \"" + block + "\"))",
						render.className);
				case HookCaller | SettingsPageCaller(_) | NoticeCaller | AdminPageCaller(_):
			}
		}
		final intros = plannedMarkupFunctions("wordpress-hx-settings-intros", PluginPlanRules.validSlug, slug -> SettingsPageCaller(slug), false);
		final notices = plannedMarkupFunctions("wordpress-hx-notice-messages", null, _ -> NoticeCaller, false);
		final bodies = plannedMarkupFunctions("wordpress-hx-admin-bodies", PluginPlanRules.validSlug, slug -> AdminPageCaller(slug), false);
		final loaded = plannedLoaded();
		final planned = hooks.concat(notices).concat([for (entry in renders.concat(intros).concat(bodies)) withLoaded(entry, loaded)]);
		for (key in loaded.keys()) {
			if (!Lambda.exists(planned, entry -> entry.loaded != null && loadedKey(entry.caller) == key)) {
				PluginErrors.WordPressHxDefect.fatal("wphx gave Haxe the result of a loader for `" + PluginError.quote(key)
					+ "`, but no markup function takes it", Context.currentPos());
			}
		}
		if (planned.length == 0) {
			return;
		}
		Context.onAfterTyping(types -> {
			for (entry in planned) {
				checkMarkupCallback(entry, types);
			}
		});
	}

	/**
		The context records of the plan's dynamic blocks, from the file that
		`wordpress-hx-planned-contexts` names: one line for each block with a
		context class, `<block name> <context class> <record>`, where the
		record is the plan's JSON of the class and its fields with their types
		and defaults (`PluginPlanCodec.contextText`). The render adapter checks
		and defaults each context value by this record. The markup and private
		PHP compiles must both agree on the field order, since a loader's
		constructor takes its arguments by position.
	**/
	static function checkPlannedContexts(privateLoader:Bool):Void {
		final path = Context.definedValue("wordpress-hx-planned-contexts");
		if (path == null || path.length == 0) {
			return;
		}
		final line = ~/^([a-z][a-z0-9-]*\/[a-z][a-z0-9-]*) ([A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*) (\{.*\})$/;
		final contexts = [
			for (entry in File.getContent(path).split("\n"))
				if (entry.length > 0) {
					if (!line.match(entry)) {
						PluginErrors.WordPressHxDefect.fatal("wphx gave Haxe the block context entry `" + PluginError.quote(entry) + "`, which it cannot read",
							Context.currentPos());
					}
					{block: line.matched(1), className: line.matched(2), text: line.matched(3)};
				}
		];
		Context.onAfterTyping(_ -> {
			for (planned in contexts) {
				checkPlannedContext(planned.block, planned.className, planned.text, privateLoader);
			}
		});
	}

	/**
		A block's context class as the plan records it (`planned`, the JSON
		of `PluginPlanCodec.contextText`) must be what the class declares: the
		same fields, in order, of the same types, with the same defaults.
	**/
	static function checkPlannedContext(block:String, className:String, planned:String, privateLoader:Bool):Void {
		final owner = switch Context.getType(className) {
			case TInst(reference, _): reference.get();
			case _: PluginErrors.PlanDiffers.fail("The plugin plan gives the block `" + block + "` the context class `" + className +
					"`, which is not a class", Context.currentPos());
		};
		final fields = contextFields(owner);
		final declared = PluginPlanCodec.contextText({className: className, fields: fields});
		if (declared != planned) {
			// Quote both from the first field that differs, which fits a report's quote.
			var same = 0;
			while (same < planned.length && same < declared.length && planned.charCodeAt(same) == declared.charCodeAt(same)) {
				same++;
			}
			final named = planned.lastIndexOf("{\"name\":", same);
			final keyed = planned.lastIndexOf("{\"key\":", same);
			final field = keyed > named ? keyed : named;
			final from = field < 0 ? 0 : field;
			PluginErrors.PlanDiffers.fail("The plugin plan gives the block `" + block + "` the context field `" + PluginError.quote(planned.substr(from))
				+ "`, but the context class `" + className + "` declares `" + PluginError.quote(declared.substr(from)) + "`",
				owner.pos);
		}
		if (privateLoader) {
			// The PHP adapter calls new with checked values in plan order. Matching fields alone
			// cannot prove that a custom constructor assigns them to the same properties.
			final constructor = owner.constructor == null ? null : owner.constructor.get();
			final ordered = constructor != null && constructor.meta.has(":compilerGenerated") && switch Context.follow(constructor.type) {
				case TFun(arguments, _): [for (argument in arguments) argument.name].join(",") == [for (field in fields) field.name].join(",");
				case _: false;
			};
			if (!ordered) {
				PluginErrors.PlanDiffers.fail("The loader of `"
					+ block
					+ "` needs the generated context constructor of `"
					+ className
					+ "` in field order. Remove any explicit constructor and keep the same fields for PHP",
					owner.pos);
			}
		}
	}

	/**
		The entries of `wordpress-hx-markup-loaded`, each
		`block:<block name>=<parameter>:<signature>`,
		`intro:<page slug>=<parameter>:<signature>` or
		`page:<page slug>=0:<parameter>:<signature>`, separated by `;`: the
		markup function's parameter that takes a loader's result, and that
		result as `RestRules.responseSignature` writes it (which writes `;`
		in a string as `\u003b`). The parameter is the second one, or, written
		`<index>:<parameter>`, the one at that index from 0: a render function
		takes a block's context record and inner content before it.
	**/
	static function plannedLoaded():Map<String, LoadedParameter> {
		final result = new Map<String, LoadedParameter>();
		final value = Context.definedValue("wordpress-hx-markup-loaded");
		if (value == null || value.length == 0) {
			return result;
		}
		final indexed = ~/^(0|[1-9][0-9]?):/;
		for (entry in value.split(";")) {
			final equals = entry.indexOf("=");
			final key = equals < 0 ? "" : entry.substring(0, equals);
			final written = equals < 0 ? "" : entry.substring(equals + 1);
			final index = indexed.match(written) ? Std.parseInt(indexed.matched(1)) : 1;
			final rest = indexed.match(written) ? written.substr(indexed.matched(0).length) : written;
			final colon = rest.indexOf(":");
			final name = colon < 0 ? "" : rest.substring(0, colon);
			final valid = (StringTools.startsWith(key, "block:") && PluginPlanRules.validBlockName(key.substr("block:".length)))
				|| (StringTools.startsWith(key, "intro:") && PluginPlanRules.validSlug(key.substr("intro:".length)))
				|| (StringTools.startsWith(key, "page:") && PluginPlanRules.validSlug(key.substr("page:".length)));
			if (!valid || !PluginPlanRules.haxeIdentifier(name) || colon == rest.length - 1 || result.exists(key)) {
				PluginErrors.WordPressHxDefect.fatal("wphx gave Haxe the loader result entry `" + PluginError.quote(entry) + "`, which it cannot read",
					Context.currentPos());
			}
			result.set(key, {name: name, index: index, signature: rest.substr(colon + 1)});
		}
		return result;
	}

	static function loadedKey(caller:MarkupCaller):String {
		return switch caller {
			case HookCaller | NoticeCaller: "";
			case BlockCaller(block): "block:" + block;
			case SettingsPageCaller(slug): "intro:" + slug;
			case AdminPageCaller(slug): "page:" + slug;
		};
	}

	static function withLoaded(planned:PlannedMarkupFunction, loaded:Map<String, LoadedParameter>):PlannedMarkupFunction {
		return {
			caller: planned.caller,
			className: planned.className,
			methodName: planned.methodName,
			parameters: planned.parameters,
			settings: planned.settings,
			result: planned.result,
			loaded: loaded.get(loadedKey(planned.caller)),
			query: null,
			body: null,
			choice: null
		};
	}

	/**
		Refuse `wordpresshx.api` in the reflaxe.php compile of the markup
		package `markupPackage`. reflaxe.php compiles the package and the
		project code it uses into the plugin's public PHP, and the API reads
		WordPress through PHP code that only stock Haxe compiles; without this
		check such code would type against the API's non-PHP bodies, which only
		throw.

		The error points at markup code. An expression in a markup-package class
		that names an API class is refused there. So is one that names a
		project class outside the package that uses the API, directly or
		through other project classes: that class may be a route handler that
		uses the API correctly, so the message names it and its API use instead
		of blaming it. Project code is the code below `reflaxe_php_source_root`.
		Only expressions that name an API class count: a type annotation alone,
		or an inlined constant such as `Posts.MAX_PER_PAGE`, does not (reflaxe.php
		refuses a record parameter on its own).

		`wphx` passes this macro after `reflaxe.php.compiler.CompilerInit.Start()`.
		Haxe 4.3.7 runs the after-typing callback registered last first
		(observed), so this check runs before reflaxe.php lowers the same code;
		it is fatal, so reflaxe.php's own error about the value it cannot lower
		does not follow it.
	**/
	public static function rejectApiInMarkup(markupPackage:String):Void {
		final sourceRoot = Context.definedValue("reflaxe_php_source_root");
		if (sourceRoot == null || sourceRoot.length == 0) {
			return;
		}
		final root = absolutePath(sourceRoot) + "/";
		Context.onAfterTyping(types -> {
			final project = new Map<String, Array<TypedExpr>>();
			final markup:Array<String> = [];
			for (type in types) {
				switch type {
					case TClassDecl(reference):
						final owner = reference.get();
						if (!StringTools.startsWith(absolutePath(Context.getPosInfos(owner.pos).file), root)) {
							continue;
						}
						final ownerPath = owner.pack.concat([owner.name]).join(".");
						project.set(ownerPath, classBodies(owner));
						if (StringTools.startsWith(ownerPath, markupPackage + ".")) {
							markup.push(ownerPath);
						}
					case _:
				}
			}
			markup.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
			final reached = new Map<String, Null<ApiUse>>();
			for (ownerPath in markup) {
				for (body in requiredBodies(project, ownerPath)) {
					rejectApiUse(markupPackage, ownerPath, body, project, reached);
				}
			}
		});
	}

	static function isPostDate(type:Type):Bool {
		return switch Context.follow(type) {
			case TAbstract(_.get() => {module: POST_DATE}, _): true;
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]): isPostDate(inner);
			case _: false;
		};
	}

	static function classBodies(owner:ClassType):Array<TypedExpr> {
		final fields = owner.fields.get().concat(owner.statics.get());
		if (owner.constructor != null) {
			fields.push(owner.constructor.get());
		}
		final bodies:Array<TypedExpr> = [];
		for (field in fields) {
			final body = field.expr();
			if (body != null) {
				bodies.push(body);
			}
		}
		if (owner.init != null) {
			bodies.push(owner.init);
		}
		return bodies;
	}

	static function requiredBodies(project:Map<String, Array<TypedExpr>>, path:String):Array<TypedExpr> {
		final bodies = project.get(path);
		return bodies == null ? [] : bodies;
	}

	/** The class that the writes of `Posts` expand to a call of. */
	static inline final API_WRITES = "wordpresshx.api._internal.TypedWrites";

	/** The class that the reads of `Posts` expand to a call of; an author wrote `Posts`. */
	static inline final API_READS = "wordpresshx.api._internal.TypedReads";

	/** The class that firing a hook expands to a call of, outside the PHP compile. */
	static inline final API_FIRED = "wordpresshx.api._internal.FiredHooks";

	static function writtenApi(path:String):String {
		return path == API_READS ? "wordpresshx.api.Posts" : path;
	}

	static function isApiPath(path:String):Bool {
		return StringTools.startsWith(path, "wordpresshx.api.");
	}

	/** In a markup-package class: refuse an expression that names the API or project code that uses it. */
	static function rejectApiUse(markupPackage:String, ownerPath:String, expression:TypedExpr, project:Map<String, Array<TypedExpr>>,
			reached:Map<String, Null<ApiUse>>):Void {
		final used = usedType(expression);
		if (used != null) {
			final usedPath = used.pack.concat([used.name]).join(".");
			if (isApiPath(usedPath)) {
				if (usedPath == API_WRITES) {
					PluginErrors.ApiWriteInMarkup.fatal("`"
						+ ownerPath
						+ "` writes to WordPress with `Posts`, but code in the markup package only renders the values it is given",
						expression.pos);
				}
				if (usedPath == API_FIRED) {
					PluginErrors.HookFiredInMarkup.fatal("`"
						+ ownerPath
						+ "` fires a hook, but code in the markup package only renders the values it is given", expression.pos);
				}
				PluginErrors.ApiInMarkup.fatal("`"
					+ ownerPath
					+ "` uses `"
					+ writtenApi(usedPath)
					+ "`, which reads WordPress, but code in the markup package only renders the values it is given",
					writtenApi(usedPath), expression.pos);
			}
			if (project.exists(usedPath) && !StringTools.startsWith(usedPath, markupPackage + ".")) {
				final use = apiUse(usedPath, project, reached);
				if (use != null) {
					final location = PositionTools.toLocation(use.position);
					if (use.api == API_WRITES) {
						PluginErrors.ApiWriteInMarkup.fatal("`"
							+ ownerPath
							+ "` uses `"
							+ usedPath
							+ "`, which writes to WordPress with `Posts` at line "
							+ location.range.start.line
							+ " of `"
							+ use.owner
							+ "`, but code in the markup package only renders the values it is given",
							expression.pos);
					}
					if (use.api == API_FIRED) {
						PluginErrors.HookFiredInMarkup.fatal("`"
							+ ownerPath
							+ "` uses `"
							+ usedPath
							+ "`, which fires a hook at line "
							+ location.range.start.line
							+ " of `"
							+ use.owner
							+ "`, but code in the markup package only renders the values it is given",
							expression.pos);
					}
					PluginErrors.ApiInMarkup.fatal("`"
						+ ownerPath
						+ "` uses `"
						+ usedPath
						+ "`, which uses `"
						+ writtenApi(use.api)
						+ "` at line "
						+ location.range.start.line
						+ " of `"
						+ use.owner
						+ "`, but code in the markup package only renders the values it is given",
						usedPath, expression.pos);
				}
			}
		}
		switch expression.expr {
			// In other code, the operators of `PostDate` refuse this; reflaxe.php compiles it without them.
			case TBinop(OpAdd | OpAssignOp(OpAdd), left, right) if (isPostDate(left.t) || isPostDate(right.t)):
				PluginErrors.DateInMarkupText.fatal("`" + ownerPath + "` has a `PostDate` in a text, which would show the date in UTC", expression.pos);
			case _:
		}
		TypedExprTools.iter(expression, inner -> rejectApiUse(markupPackage, ownerPath, inner, project, reached));
	}

	/**
		The first API use of a project class outside the markup package,
		directly or through the project classes it names, or null. A class on
		the current path counts as not reaching the API, so a cycle ends.
	**/
	static function apiUse(path:String, project:Map<String, Array<TypedExpr>>, reached:Map<String, Null<ApiUse>>):Null<ApiUse> {
		if (reached.exists(path)) {
			return reached.get(path);
		}
		reached.set(path, null);
		var found:Null<ApiUse> = null;
		function visit(expression:TypedExpr):Void {
			if (found != null) {
				return;
			}
			final used = usedType(expression);
			if (used != null) {
				final usedPath = used.pack.concat([used.name]).join(".");
				if (isApiPath(usedPath)) {
					found = {api: usedPath, owner: path, position: expression.pos};
					return;
				}
				if (usedPath != path && project.exists(usedPath)) {
					final inner = apiUse(usedPath, project, reached);
					if (inner != null) {
						found = inner;
						return;
					}
				}
			}
			TypedExprTools.iter(expression, visit);
		}
		for (body in requiredBodies(project, path)) {
			visit(body);
		}
		reached.set(path, found);
		return found;
	}

	/**
		A static field of a class, or null when the type is not a class or has
		no such field. The editor compile checked that the class's module file
		exists, so any error typing it is a real one and is reported as is.
	**/
	static function staticField(className:String, methodName:String):Null<ClassField> {
		return switch Context.getType(className) {
			case TInst(reference, _): Lambda.find(reference.get().statics.get(), candidate -> candidate.name == methodName);
			case _: null;
		};
	}

	/**
		The entries of one define; `key` accepts the `<key>=` prefix that the
		define's entries need, or is null when they have none. An entry of
		`wordpress-hx-private-callbacks` (`results`) may end with
		`:<result type>`. A parameter typed `String`, `Int`, `Bool`, or
		`WP_Post` is a WordPress value; one typed with a class path is a settings object,
		and those come last.
	**/
	static function plannedMarkupFunctions(define:String, key:Null<String->Bool>, caller:String->MarkupCaller, results:Bool):Array<PlannedMarkupFunction> {
		final value = Context.definedValue(define);
		if (value == null || value.length == 0) {
			return [];
		}
		final pattern = ~/^(?:([a-z0-9][a-z0-9\/-]*)=)?([A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*)\.([A-Za-z_][A-Za-z0-9_]*)\(((?:[A-Za-z_][A-Za-z0-9_]*:[A-Za-z_][A-Za-z0-9_.]*(?:,[A-Za-z_][A-Za-z0-9_]*:[A-Za-z_][A-Za-z0-9_.]*)*)?)\)(?::(String|Int|Bool|Void))?$/;
		final typePath = ~/^[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*$/;
		return [
			for (entry in value.split(";")) {
				final matched = pattern.match(entry);
				final prefix = matched ? pattern.matched(1) : null;
				final result = matched ? pattern.matched(5) : null;
				if (!matched || (prefix != null) != (key != null) || (key != null && !key(prefix)) || (result != null && !results)) {
					PluginErrors.WordPressHxDefect.fatal("wphx gave Haxe the callback entry `" + PluginError.quote(entry) + "`, which it cannot read",
						Context.currentPos());
				}
				final listed = pattern.matched(4);
				final parameters:Array<PluginHookParameter> = [];
				final settings:Array<PluginSettingsParameter> = [];
				if (listed.length > 0) {
					for (parameter in listed.split(",")) {
						final parts = parameter.split(":");
						switch parts[1] {
							case "String" | "Int" | "Bool" | "WP_Post" if (settings.length > 0):
								PluginErrors.WordPressHxDefect.fatal("wphx gave Haxe the callback entry `" + PluginError.quote(entry)
									+ "`, which lists a WordPress value after a settings object",
									Context.currentPos());
							case "String":
								parameters.push({name: parts[0], type: HookString});
							case "Int":
								parameters.push({name: parts[0], type: HookInt});
							case "Bool":
								parameters.push({name: parts[0], type: HookBool});
							case "WP_Post":
								parameters.push({name: parts[0], type: HookWpPost});
							case other if (PluginPlanRules.whole(typePath, other)):
								settings.push({name: parts[0], className: other});
							case other:
								PluginErrors.WordPressHxDefect.fatal("wphx gave Haxe the callback entry `" + PluginError.quote(entry)
									+ "`, whose parameter type `" + other + "` it cannot read",
									Context.currentPos());
						}
					}
				}
				{
					caller: caller(prefix),
					className: pattern.matched(2),
					methodName: pattern.matched(3),
					parameters: parameters,
					settings: settings,
					result: switch result {
						case null: null;
						case "String": HookString;
						case "Int": HookInt;
						case "Bool": HookBool;
						case "Void": HookVoid;
						case other: PluginErrors.WordPressHxDefect.fatal("wphx gave Haxe the callback entry `" + PluginError.quote(entry)
								+ "`, whose result type `" + other + "` it cannot read",
								Context.currentPos());
					},
					loaded: null,
					query: null,
					body: null,
					choice: null
				};
			}
		];
	}

	/**
		Whether a function's parameters are exactly the planned ones: the
		WordPress values by name and native type, then the settings objects
		by name and settings class, each required and not `Null`.
	**/
	static function takesPlanned(given:Array<{name:String, opt:Bool, t:Type}>, planned:PlannedMarkupFunction):Bool {
		final loaded = planned.loaded;
		final arguments = given.copy();
		if (loaded != null) {
			// The loader's result, second or after a block's context and inner content, is checked by checkMarkupCallback.
			if (arguments.length <= loaded.index || arguments[loaded.index].name != loaded.name) {
				return false;
			}
			arguments.splice(loaded.index, 1);
		}
		// The query values and the body, after the WordPress values, are checked by checkPrivateRecord.
		for (record in [
			{name: QUERY_PARAMETER, planned: planned.query},
			{name: BODY_PARAMETER, planned: planned.body}
		]) {
			if (record.planned != null) {
				final at = planned.parameters.length;
				if (arguments.length <= at || arguments[at].name != record.name || arguments[at].opt) {
					return false;
				}
				arguments.splice(at, 1);
			}
		}
		final parameters = planned.parameters;
		final settings = planned.settings;
		if (arguments.length != parameters.length + settings.length) {
			return false;
		}
		var same = true;
		for (index in 0...arguments.length) {
			final argument = arguments[index];
			same = same && !argument.opt;
			if (index < parameters.length) {
				same = same
					&& argument.name == parameters[index].name
					&& exactly(argument.t, type -> plannedValueType(type, planned) == parameters[index].type);
			} else {
				// A record or settings class, or the type of a block's inner content (`BlockContent`), an abstract.
				final setting = settings[index - parameters.length];
				same = same
					&& argument.name == setting.name
					&& exactly(argument.t, type -> (classPath(type) ?? abstractPath(type)) == setting.className);
			}
		}
		return same;
	}

	/** A planned signature as `(<name>:<type>, ...)`, the WordPress values and then the settings objects. */
	static function plannedSignature(planned:PlannedMarkupFunction):String {
		final listed = [for (parameter in planned.parameters) parameter.name + ":" + parameter.type].concat([
			for (setting in planned.settings)
				setting.name + ":" + setting.className
		]);
		final loaded = planned.loaded;
		if (loaded != null) {
			listed.insert(loaded.index, loaded.name + ":" + loaded.signature);
		}
		final body = planned.body;
		if (body != null) {
			listed.insert(planned.parameters.length, BODY_PARAMETER + ":" + body);
		}
		final query = planned.query;
		if (query != null) {
			listed.insert(planned.parameters.length, QUERY_PARAMETER + ":" + query);
		}
		return "(" + listed.join(", ") + ")";
	}

	static function checkMarkupCallback(planned:PlannedMarkupFunction, types:Array<ModuleType>):Void {
		final className = planned.className;
		final methodName = planned.methodName;
		final parameters = planned.parameters;
		final signature = "`" + className + "." + methodName + plannedSignature(planned) + ":ServerMarkup`";
		final subject = switch planned.caller {
			case HookCaller: "The plugin plan has the hook callback " + signature;
			case BlockCaller(block): "The plugin plan renders the block `" + block + "` with " + signature;
			case SettingsPageCaller(slug): "The plugin plan prints the intro of the settings page `" + slug + "` with " + signature;
			case NoticeCaller: "The plugin plan shows the admin notice whose message is " + signature;
			case AdminPageCaller(slug): "The plugin plan prints the admin page `" + slug + "` with " + signature;
		};
		final display = className + "." + methodName;
		var owner:Null<ClassType> = null;
		for (type in types) {
			switch type {
				case TClassDecl(reference) if (reference.get().pack.concat([reference.get().name]).join(".") == className):
					owner = reference.get();
				case _:
			}
		}
		if (owner == null) {
			PluginErrors.PlanDiffers.fail(subject + ", but the markup package has no class `" + className + "`", Context.currentPos());
		}
		final field = Lambda.find(owner.statics.get(), candidate -> candidate.name == methodName);
		if (field == null) {
			PluginErrors.PlanDiffers.fail(subject + ", but `" + className + "` has no static method `" + methodName + "`", owner.pos);
		}
		// The adapter calls the PHP class and method named after the Haxe path, so
		// nothing may rename either one (the stock compile applies the same rules to
		// hook callbacks it types; a render function is typed only here).
		if (owner.module != className || owner.isPrivate || owner.isExtern || owner.params.length != 0 || owner.meta.has(":native")
			|| field.params.length != 0 || field.meta.has(":native")) {
			PluginErrors.PlanDiffers.fail(subject
				+ ", but `"
				+ display
				+ "` is not a method of the main class of its module, without type parameters, `extern` or `@:native`",
				field.pos);
		}
		for (type in types) {
			switch type {
				case TClassDecl(reference):
					final other = reference.get();
					if (other != owner && nativeName(other.meta) == className) {
						final otherPath = other.pack.concat([other.name]).join(".");
						PluginErrors.CallbackModifier.fail("`"
							+ otherPath
							+ "` takes the PHP name of the markup class `"
							+ className
							+ "` with `@:native`, so the generated PHP would call the wrong class",
							"@:native", otherPath, other.pos);
					}
					if (other == owner) {
						for (candidate in other.statics.get().concat(other.fields.get())) {
							final renamed = nativeName(candidate.meta);
							if (candidate != field && renamed != null && renamed.toLowerCase() == methodName.toLowerCase()) {
								final renamedPath = className + "." + candidate.name;
								PluginErrors.CallbackModifier.fail("`"
									+ renamedPath
									+ "` takes the PHP name of the markup function `"
									+ display
									+ "` with `@:native`, so the generated PHP would call the wrong method",
									"@:native", renamedPath, candidate.pos);
							}
						}
					}
				case _:
			}
		}
		final modifier = methodModifier(field);
		if (modifier != null) {
			if (modifier == "var") {
				PluginErrors.CallbackNotStaticMethod.fail("Markup function `" + display + "` is a variable, not a method", field.pos);
			}
			PluginErrors.CallbackModifier.fail("Markup function `" + display + "` is `" + modifier + "`, so the generated PHP cannot call it by its name",
				modifier, display, field.pos);
		}
		final matches = switch Context.follow(field.type) {
			case TFun(arguments, result) if (field.isPublic && exactly(result, isServerMarkup)):
				takesPlanned(arguments, planned);
			case _: false;
		};
		if (!matches) {
			PluginErrors.PlanDiffers.fail(subject + ", but the markup package declares `" + display + "` as `" + (field.isPublic ? "" : "private ")
				+ PluginError.typeText(field.type) + "`",
				field.pos);
		}
		final loaded = planned.loaded;
		if (loaded != null) {
			switch Context.follow(field.type) {
				case TFun(arguments, _):
					final actual = RestRules.responseSignature(loaderValue(arguments[loaded.index].t,
						"Markup function `" + display + "` parameter `" + loaded.name + "`", display, null, field.pos, true),
						false);
					if (actual != loaded.signature) {
						final fact = differingPart(loaded.signature, actual);
						PluginErrors.PlanDiffers.fail("The plugin plan passes `" + display + "` its parameter `" + loaded.name + "` with " + fact.subject
							+ " as `" + fact.planned + "`, but the markup package declares `" + fact.declared + "`",
							field.pos);
					}
				case _:
			}
		}
		for (parameter in parameters) {
			if (PhpTargetRules.isSuperglobal(parameter.name)) {
				PluginErrors.SuperglobalParameter.fail("Markup function `" + display + "` parameter `" + parameter.name
					+ "` has the name of the PHP superglobal `$" + parameter.name + "`, which PHP does not allow as a parameter name",
					parameter.name, StringTools.replace(parameter.name, "_", "").toLowerCase(), field.pos);
			}
		}
	}

	/**
		Check, inside the private stock compile, every Haxe method that a
		generated adapter calls with named values: the hook callbacks outside
		the markup package, the route handlers, and the sanitize callbacks. The
		plan names their parameters, and an adapter passes the WordPress
		values and then a settings object for each settings class, in that
		order, so each method must take exactly the planned parameters, by
		name and by type. A hook or sanitize callback must also return the
		planned type: a filter adapter returns its callback's result, and an
		action adapter drops it. A rewritten plan that turns a WordPress
		argument into a settings object, names another settings class, or
		turns a filter into an action fails here at the method.
		`wordpress-hx-private-callbacks` lists them as
		`<class>.<method>(<name>:<type>,...)`, followed by `:<result type>` for
		a hook or sanitize callback, separated by `;`.
	**/
	public static function checkPrivateCallbacks():Void {
		AdminPageMacros.checkForms();
		checkPlannedContexts(true);
		final queries = [
			for (entry in plannedResponses("wordpress-hx-private-queries"))
				entry.handler => entry.answer
		];
		final bodies = [
			for (entry in plannedResponses("wordpress-hx-private-bodies"))
				entry.handler => entry.answer
		];
		final choices = [
			for (entry in plannedResponses("wordpress-hx-private-choices"))
				entry.handler => entry.answer
		];
		final planned = [
			for (entry in plannedMarkupFunctions("wordpress-hx-private-callbacks", null, _ -> HookCaller, true)) {
				final method = entry.className + "." + entry.methodName;
				withRecords(entry, queries.get(method), bodies.get(method), choices.get(method));
			}
		];
		final responses = plannedResponses("wordpress-hx-private-responses");
		final loaderResults = plannedResponses("wordpress-hx-private-loader-results");
		if (planned.length == 0 && responses.length == 0 && loaderResults.length == 0) {
			return;
		}
		Context.onAfterTyping(types -> {
			for (entry in planned) {
				checkPrivateCallback(entry, types);
			}
			for (entry in responses) {
				checkPrivateResponse(entry.handler, entry.answer, types, false);
			}
			for (entry in loaderResults) {
				checkPrivateResponse(entry.handler, entry.answer, types, true);
			}
		});
	}

	/**
		A planned function with the query signature that
		`wordpress-hx-private-queries` gives its handler, the body signature
		that `wordpress-hx-private-bodies` gives it, and the closed set that
		`wordpress-hx-private-choices` gives a sanitize callback, or none.
	**/
	static function withRecords(planned:PlannedMarkupFunction, query:Null<String>, body:Null<String>, choice:Null<String>):PlannedMarkupFunction {
		return {
			caller: planned.caller,
			className: planned.className,
			methodName: planned.methodName,
			parameters: planned.parameters,
			settings: planned.settings,
			result: planned.result,
			loaded: planned.loaded,
			query: query,
			body: body,
			choice: choice
		};
	}

	/**
		The entries of `wordpress-hx-private-responses`, each
		`<class>.<method>=<answer>`, separated by `;`: the answer the plan
		records for a route handler, written by `RestRules.responseSignature`.
	**/
	static function plannedResponses(define:String):Array<{handler:String, answer:String}> {
		final value = Context.definedValue(define);
		if (value == null || value.length == 0) {
			return [];
		}
		return [
			for (entry in value.split(";")) {
				final split = entry.indexOf("=");
				if (split < 1 || !PluginPlanRules.haxeTypePath(entry.substring(0, split))) {
					PluginErrors.WordPressHxDefect.fatal("wphx gave Haxe the answer entry `" + PluginError.quote(entry) + "`, which it cannot read",
						Context.currentPos());
				}
				{handler: entry.substring(0, split), answer: entry.substring(split + 1)};
			}
		];
	}

	/**
		Check, inside the private stock compile, that a route handler returns
		the answer the plan records. The REST adapter checks the answer
		against the planned type, so a rewritten plan that plans another type
		would answer 500 for every correct result, or let a wrong one through.
	**/
	static function checkPrivateResponse(handler:String, answer:String, types:Array<ModuleType>, loader:Bool):Void {
		final split = handler.lastIndexOf(".");
		final className = handler.substring(0, split);
		final methodName = handler.substring(split + 1);
		final subject = loader ? "The plugin plan checks that the loader `" + handler + "` returns `" + answer + "`" : "The plugin plan checks that `"
			+ handler
			+ "` answers `"
			+ answer
			+ "`";
		var owner:Null<ClassType> = null;
		for (type in types) {
			switch type {
				case TClassDecl(reference) if (reference.get().pack.concat([reference.get().name]).join(".") == className):
					owner = reference.get();
				case _:
			}
		}
		if (owner == null) {
			PluginErrors.PlanDiffers.fail(subject + ", but the source has no class `" + className + "`", Context.currentPos());
		}
		final field = Lambda.find(owner.statics.get(), candidate -> candidate.name == methodName);
		if (field == null) {
			PluginErrors.PlanDiffers.fail(subject + ", but `" + className + "` has no static method `" + methodName + "`", owner.pos);
		}
		final result = switch Context.follow(field.type) {
			case TFun(_, returned): returned;
			case _: PluginErrors.PlanDiffers.fail(subject + ", but `" + handler + "` is not a function", field.pos);
		};
		final actual = if (loader) {
			RestRules.responseSignature(loaderValue(result, "Loader `" + handler + "`", handler, null, field.pos, false), false);
		} else {
			final real = routeResult(result, "`Rest.get` handler `" + handler + "`", handler, field.pos);
			RestRules.responseSignature(real.response, real.nullable);
		};
		if (actual != answer) {
			PluginErrors.PlanDiffers.fail(subject + ", but `" + handler + "` returns `" + actual + "`", field.pos);
		}
	}

	static function checkPrivateCallback(planned:PlannedMarkupFunction, types:Array<ModuleType>):Void {
		final signature = planned.className + "." + planned.methodName + plannedSignature(planned);
		final subject = "The plugin plan calls `" + signature + "`";
		final display = planned.className + "." + planned.methodName;
		var owner:Null<ClassType> = null;
		for (type in types) {
			switch type {
				case TClassDecl(reference) if (reference.get().pack.concat([reference.get().name]).join(".") == planned.className):
					owner = reference.get();
				case _:
			}
		}
		if (owner == null) {
			PluginErrors.PlanDiffers.fail(subject + ", but the source has no class `" + planned.className + "`", Context.currentPos());
		}
		final field = Lambda.find(owner.statics.get(), candidate -> candidate.name == planned.methodName);
		if (field == null) {
			PluginErrors.PlanDiffers.fail(subject + ", but `" + planned.className + "` has no static method `" + planned.methodName + "`", owner.pos);
		}
		final matches = switch Context.follow(field.type) {
			case TFun(arguments, _): takesPlanned(arguments, planned);
			case _: false;
		};
		if (!matches) {
			PluginErrors.PlanDiffers.fail(subject + ", but the source declares `" + display + "` as `" + PluginError.typeText(field.type) + "`", field.pos);
		}
		final result = planned.result;
		final returns = switch Context.follow(field.type) {
			case TFun(_, type): result == null || (result == HookVoid ? isVoid(type) : exactly(type,
					candidate -> plannedValueType(candidate, planned) == result));
			case _: false;
		};
		if (!returns) {
			PluginErrors.PlanDiffers.fail(subject + " for a `" + result + "` result, but the source declares `" + display + "` as `"
				+ PluginError.typeText(field.type) + "`", field.pos);
		}
		final query = planned.query;
		if (query != null) {
			checkPrivateQuery(display, query, field);
		}
		final body = planned.body;
		if (body != null) {
			checkPrivateBody(display, body, field);
		}
	}

	/** A route handler's parameter of this name, which `checkPrivateCallback` has found in its place. */
	static function plannedArgument(handler:String, name:String, planned:String, what:String, field:ClassField):{name:String, opt:Bool, t:Type} {
		final arguments = switch Context.follow(field.type) {
			case TFun(arguments, _): arguments;
			case _: PluginErrors.PlanDiffers.fail("The plugin plan passes `" + handler + "` " + what + ", but it is not a function", field.pos);
		};
		final argument = Lambda.find(arguments, candidate -> candidate.name == name);
		if (argument == null) {
			PluginErrors.PlanDiffers.fail("The plugin plan passes `" + handler + "` " + what + " `" + planned + "`, but it takes no `" + name + "`", field.pos);
		}
		return argument;
	}

	/**
		Check, inside the private stock compile, that a route handler's
		`body` parameter has the record the plan records. The REST adapter
		decodes the request body into the planned record, so a rewritten plan
		that plans another one would hand the handler values of other types
		than it declares.
	**/
	static function checkPrivateBody(handler:String, planned:String, field:ClassField):Void {
		final argument = plannedArgument(handler, BODY_PARAMETER, planned, "the JSON body", field);
		final role = "`Rest` handler `" + handler + "`";
		final actual = RestRules.bodySignature(bodyFields(argument, role, role + " parameter `body`", handler, field.pos));
		if (actual != planned) {
			PluginErrors.PlanDiffers.fail("The plugin plan passes `" + handler + "` the JSON body `" + planned + "`, but its `body` has type `" + actual + "`",
				field.pos);
		}
	}

	/**
		Check, inside the private stock compile, that a route handler's
		`query` parameter has the record the plan records, defaults included.
		The route registers the planned `args` and its adapter reads the
		planned values, so a rewritten plan would hand the handler values of
		other types, or other defaults, than it declares.
	**/
	static function checkPrivateQuery(handler:String, planned:String, field:ClassField):Void {
		final argument = plannedArgument(handler, QUERY_PARAMETER, planned, "the query values", field);
		final role = "`Rest` handler `" + handler + "`";
		final actual = RestRules.querySignature(queryFields(argument, role, role + " parameter `query`", handler, field.pos));
		if (actual != planned) {
			PluginErrors.PlanDiffers.fail("The plugin plan passes `" + handler + "` the query values `" + planned + "`, but its `query` is the record `"
				+ actual + "`", field.pos);
		}
	}

	/** The string of a `@:native("...")`, or null. */
	static function nativeName(meta:MetaAccess):Null<String> {
		for (entry in meta.extract(":native")) {
			switch entry.params {
				case [{expr: EConst(CString(name, _))}]:
					return name;
				case _:
			}
		}
		return null;
	}

	/**
		Whether `test` accepts the type, which must not be `Null<T>` at any
		typedef level. `Context.follow` unwraps `Null<T>`, but a function that
		may return null does not return exactly `ServerMarkup`, and a nullable
		parameter is not the native type the adapter checks.
	**/
	static function exactly(type:Type, test:Type->Bool):Bool {
		return switch type {
			case TAbstract(reference, [_]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				false;
			case TMono(_) | TLazy(_) | TType(_, _):
				final next = Context.follow(type, true);
				next == type ? test(type) : exactly(next, test);
			case _:
				test(type);
		};
	}

	/** The native type of a value that the planned function takes or returns: text also for the planned closed set, and for no other one. */
	static function plannedValueType(type:Type, planned:PlannedMarkupFunction):Null<PluginHookValue> {
		final set = planned.choice == null ? null : ClosedSet.of(type);
		if (set == null) {
			return planned.choice == null ? hookValueType(type) : null;
		}
		final words = [for (constant in ClosedSet.constants(set)) constant.word ?? ""];
		return RestRules.responseSignature(ResponseStringEnum(words), false) == planned.choice ? HookString : null;
	}

	/** The value type of a hook argument: those of `markupParameterType`, and `HookPost`. */
	static function hookValueType(type:Type):Null<PluginHookValue> {
		return abstractPath(type) == "wordpresshx.api.HookPost" ? HookWpPost : markupParameterType(type);
	}

	static function markupParameterType(type:Type):Null<PluginHookValue> {
		return switch Context.follow(type) {
			case TInst(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "String"): HookString;
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Int"): HookInt;
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Bool"): HookBool;
			case _: null;
		};
	}

	/**
		Replace each function body of a markup-package class with a
		placeholder; see markupLane. An `inline` function loses `inline` too:
		Haxe would otherwise copy the placeholder into a stock caller and leave
		no reference for checkMarkupBoundary to find.
	**/
	public static function markupSignatures():Array<Field> {
		final fields = Context.getBuildFields();
		for (field in fields) {
			switch field.kind {
				case FFun(fn) if (fn.expr != null && !Lambda.has(field.access, AMacro)):
					if (field.access.remove(AInline)) {
						// The callback checks still refuse it (methodModifier).
						field.meta = (field.meta == null ? [] : field.meta).concat([{name: INLINE_META, pos: field.pos}]);
					}
					fn.expr = {expr: EThrow(macro "compiled by reflaxe.php"), pos: field.pos};
				case _:
			}
		}
		return fields;
	}

	/** Marks a markup function that markupSignatures made non-inline. */
	static inline final INLINE_META = ":wordpressHxInline";

	/**
		The modifier that keeps a callback from being a normal static method
		(`inline`, `dynamic`, `macro`, or `var` for a variable), or null for a
		normal method. The generated PHP calls each callback by its name.
	**/
	static function methodModifier(field:ClassField):Null<String> {
		if (field.meta.has(INLINE_META)) {
			return "inline";
		}
		return switch field.kind {
			case FMethod(MethNormal): null;
			case FMethod(MethInline): "inline";
			case FMethod(MethDynamic): "dynamic";
			case FMethod(MethMacro): "macro";
			case FVar(_, _): "var";
		};
	}

	static function checkMarkupBoundary(pack:String, types:Array<ModuleType>):Void {
		// A display request that finds nothing at the cursor, and every usages request, reach this with code typed as written.
		if (isDisplayRequest()) {
			return;
		}
		final roots = Context.definedValue("wordpress-hx-source-roots");
		final sourceRoots = roots == null ? [] : roots.split(",");
		for (type in types) {
			switch type {
				case TClassDecl(reference):
					final owner = reference.get();
					final ownerPath = owner.pack.concat([owner.name]).join(".");
					if (inMarkup(pack, owner.pack, owner.name)) {
						// Signature-only classes never reach stock output, not even through @:keep.
						owner.exclude();
						continue;
					}
					if (!inSourceRoot(Context.getPosInfos(owner.pos).file, sourceRoots)) {
						continue;
					}
					final parents = owner.interfaces.copy();
					if (owner.superClass != null) {
						parents.push(owner.superClass);
					}
					for (parent in parents) {
						final parentType = parent.t.get();
						if (inMarkup(pack, parentType.pack, parentType.name)) {
							rejectMarkup(pack, ownerPath, parentType.pack.concat([parentType.name]).join("."), owner.pos);
						}
					}
					final fields = owner.fields.get().concat(owner.statics.get());
					if (owner.constructor != null) {
						fields.push(owner.constructor.get());
					}
					for (field in fields) {
						final body = field.expr();
						if (body != null) {
							rejectMarkupUse(pack, ownerPath, body);
						}
					}
					if (owner.init != null) {
						rejectMarkupUse(pack, ownerPath, owner.init);
					}
				case _:
			}
		}
	}

	static function rejectMarkupUse(pack:String, ownerPath:String, expression:TypedExpr):Void {
		final used = usedType(expression);
		if (used != null && inMarkup(pack, used.pack, used.name)) {
			rejectMarkup(pack, ownerPath, used.pack.concat([used.name]).join("."), expression.pos);
		}
		TypedExprTools.iter(expression, inner -> rejectMarkupUse(pack, ownerPath, inner));
	}

	/**
		The class, enum or abstract that one typed expression names directly, or
		null. A call of an abstract's method names the abstract, not the
		implementation class that Haxe generates for it.
	**/
	static function usedType(expression:TypedExpr):Null<{pack:Array<String>, name:String}> {
		return switch expression.expr {
			case TField(_, FStatic(reference, _) | FInstance(reference, _, _)) | TNew(reference, _, _) | TTypeExpr(TClassDecl(reference)):
				publicClass(reference.get());
			case TField(_, FClosure(closure, _)) if (closure != null):
				publicClass(closure.c.get());
			case TField(_, FEnum(reference, _)) | TTypeExpr(TEnumDecl(reference)):
				reference.get();
			case TTypeExpr(TAbstract(reference)):
				reference.get();
			case _:
				null;
		};
	}

	static function publicClass(classType:ClassType):{pack:Array<String>, name:String} {
		return switch classType.kind {
			case KAbstractImpl(reference): reference.get();
			case _: classType;
		};
	}

	static function inMarkup(pack:String, typePack:Array<String>, typeName:String):Bool {
		return StringTools.startsWith(typePack.concat([typeName]).join("."), pack + ".");
	}

	static function rejectMarkup(pack:String, ownerPath:String, usedPath:String, position:Position):Void {
		PluginErrors.MarkupUsedOutside.fail("`" + ownerPath + "` uses `" + usedPath + "` of the markup package `" + pack
			+ "`, which the plugin's other code cannot use", usedPath, pack,
			position);
	}

	static function inSourceRoot(path:String, roots:Array<String>):Bool {
		return PluginPlanRules.inSourceRoot(portablePath(path), roots);
	}

	/** Callbacks must live in a project source root, where the wphx build compiles and packages them. */
	static function requireProjectSource(path:String, subject:String, declaration:String, position:Position):Void {
		final roots = requiredDefine("wordpress-hx-source-roots", position).split(",");
		if (!inSourceRoot(path, roots)) {
			final shown = listed([for (root in roots) "`" + root + "`"], "and");
			PluginErrors.OutsideSourceRoots.fail(subject + " is declared outside the project's " + (roots.length == 1 ? "source root " : "source roots ")
				+ shown, roots[0], declaration,
				position);
		}
	}

	/**
		A hook callback takes a prefix of the hook's arguments, then the
		settings classes it reads (settingsParameters). `role` names the
		callback in a report, such as "`Hook.filter` callback".
	**/
	static function checkParameters(arguments:Array<{name:String, opt:Bool, t:Type}>, contract:HookContract, role:String, display:String, position:Position,
			mayBePost:Bool = false):{parameters:Array<PluginHookParameter>, settings:Array<PluginSettingsParameter>} {
		final subject = role + " `" + display + "`";
		final hookArguments = settingsSplit(arguments);
		if (hookArguments > contract.arguments.length) {
			// A declared contract says what the code firing the hook passes; WordPressHx did not review it.
			final declaration = contract.declaration;
			final passer = if (declaration == null) {
				"WordPress";
			} else if (StringTools.startsWith(declaration, "wordpresshx.CoreHooks.")) {
				"`" + declaration.substr("wordpresshx.".length) + "`";
			} else {
				"the contract declared by `" + declaration + "`";
			};
			final extra = [
				for (argument in arguments.slice(contract.arguments.length, hookArguments))
					"`" + argument.name + "`"
			];
			final passes = contract.arguments.length == 0 ? " passes no arguments to `" + contract.name + "`" : " passes at most "
				+ count(contract.arguments.length, "argument")
				+ " to `"
				+ contract.name
				+ "`: `"
				+ contractSignature(contract)
				+ "`";
			// PostTypes.saved, PostTypes.restSaved and PostTypes.afterSave: WordPress passes more arguments than a callback can take.
			final most = contract.layout != null
				&& declaration != null ? "a callback of `"
				+ declaration
				+ "` takes at most "
				+ count(contract.arguments.length, "parameter")
				+ ": `"
				+ contractSignature(contract)
				+ "`" : passer + passes;
			PluginErrors.TooManyParameters.fail(subject + " takes " + count(hookArguments, "parameter") + ", but " + most, listed(extra, "and"), display,
				position);
		}
		if (contract.isFilter && hookArguments == 0) {
			final filtered = contract.arguments[0].name + ":" + PluginError.typeText(contract.arguments[0].t);
			// A settings object cannot stand in for the filtered value.
			final found = arguments.length > 0 ? "takes the settings object `" + arguments[0].name + "` first" : "takes no parameters";
			PluginErrors.FilteredValueMissing.fail(subject + " " + found + ", but `" + contract.name + "` passes the filtered value `" + filtered + "` first",
				filtered, display, position);
		}
		final parameters:Array<PluginHookParameter> = [];
		for (index in 0...hookArguments) {
			final argument = arguments[index];
			final expected = contract.arguments[index];
			final parameter = subject + " parameter `" + argument.name + "`";
			if (argument.opt) {
				PluginErrors.OptionalParameter.fail(parameter + " is optional, but the generated PHP always passes it", argument.name, position);
			}
			if (PhpTargetRules.isSuperglobal(argument.name)) {
				PluginErrors.SuperglobalParameter.fail(parameter + " has the name of the PHP superglobal `$" + argument.name
					+ "`, which PHP does not allow as a parameter name", argument.name,
					StringTools.replace(argument.name, "_", "").toLowerCase(), position);
			}
			final type = nativeType(argument.t, type -> parameter + " has type `" + type + "`", display,
				position, mayBePost && hookValueType(expected.t) == HookWpPost);
			// PostTypes.saved and PostTypes.afterSave pass `update`, true for an update, and PostTypes.restSaved `creating`, true for a create.
			final opposite = expected.name == "update" ? "creating" : expected.name == "creating" ? "update" : null;
			final declaration = contract.declaration;
			if (contract.layout != null && opposite != null && argument.name == opposite && declaration != null) {
				final call = declaration.substr(0, declaration.indexOf("("));
				final owners = opposite == "creating" ? "`PostTypes.restSaved`" : "`PostTypes.saved` and `PostTypes.afterSave`";
				PluginErrors.FlagNamedOpposite.fail(parameter
					+ " has the name of the flag of "
					+ owners
					+ ", but `"
					+ declaration
					+ "` passes `"
					+ expected.name
					+ "`, true for "
					+ (expected.name == "update" ? "an update" : "a create"),
					argument.name, "`"
					+ expected.name
					+ "`: `"
					+ call
					+ "` passes true for "
					+ (expected.name == "update" ? "an update" : "a create"),
					position);
			}
			if (!Context.unify(expected.t, argument.t)) {
				// PostTypes.saved, PostTypes.restSaved and PostTypes.afterSave: WordPress passes an argument that no callback takes before the flag.
				final layout = contract.layout;
				final place = layout == null ? index + 1 : PluginPlanRules.takenArguments(layout, index + 1)[index] + 1;
				PluginErrors.ParameterTypeDiffers.fail(parameter + " has type `" + PluginError.typeText(argument.t) + "`, but `" + contract.name
					+ "` passes `" + expected.name + ":" + PluginError.typeText(expected.t) + "` at position " + place,
					argument.name, PluginError.typeText(expected.t), position);
			}
			parameters.push({name: argument.name, type: type});
		}
		return {
			parameters: parameters,
			settings: settingsParameters(arguments.slice(hookArguments), role, display, "the hook's own arguments", position)
		};
	}

	/**
		How many parameters come before the first settings object: WordPress
		(or the block) fills those, and the generated adapter fills the rest
		with settings objects. A parameter is a settings object when its type
		is a class instance other than `String` or `Array`, such as a
		settings class; settingsParameters then checks that it is one.
	**/
	static function settingsSplit(arguments:Array<{name:String, opt:Bool, t:Type}>):Int {
		var count = 0;
		while (count < arguments.length && !isObjectType(arguments[count].t)) {
			count++;
		}
		return count;
	}

	/** A class instance other than `String` or `Array` (through typedefs and `Null`), from no extern class: a type no WordPress value has. */
	static function isObjectType(type:Type):Bool {
		return switch Context.follow(type) {
			case TInst(reference, _): final owner = reference.get(); !owner.isExtern && !(owner.pack.length == 0
					&& (owner.name == "String" || owner.name == "Array"));
			case _: false;
		};
	}

	/**
		The settings objects a hook callback, route handler, render function
		or loader takes after the values WordPress passes: each a required,
		non-null parameter of one of the plugin's settings classes, at most
		once per class. An unknown class, another type, or `Null` fails here.
		`role` and `display` name the callback, such as "`Hook.filter`
		callback" and its method; `leading` names what comes first, such as
		"the hook's own arguments".
	**/
	static function settingsParameters(arguments:Array<{name:String, opt:Bool, t:Type}>, role:String, display:String, leading:String,
			position:Position):Array<PluginSettingsParameter> {
		final settings:Array<PluginSettingsParameter> = [];
		for (index in 0...arguments.length) {
			final argument = arguments[index];
			final parameter = role + " `" + display + "` parameter `" + argument.name + "`";
			final shownType = PluginError.typeText(argument.t);
			if (!isObjectType(argument.t)) {
				if (index == 0) {
					PluginErrors.TooManyParameters.fail(parameter
						+ ", after "
						+ leading
						+ ", has type `"
						+ shownType
						+ "`, which is not a settings class",
						"`"
						+ argument.name
						+ "`", display, position);
				}
				final problem = parameter + " comes after the settings parameter `" + arguments[0].name + "`, but " + leading + " come first";
				PluginErrors.SettingsBeforeValue.fail(problem, argument.name, arguments[0].name, position);
			}
			final className = classPath(argument.t);
			if (!Lambda.exists(declaredPages, page -> page.className == className)) {
				final known = [for (page in declaredPages) "`" + page.className + "`"];
				final problem = parameter + " has type `" + shownType + "`, which is not a settings class that `WordPress.plugin` lists";
				final choice = known.length == 0 ? "a settings class that `WordPress.plugin` lists in `settings`" : listed(known, "or");
				PluginErrors.SettingsClassNotListed.fail(problem, argument.name, choice, position);
			}
			if (argument.opt) {
				PluginErrors.OptionalParameter.fail(parameter + " is optional, but the generated PHP always passes the settings", argument.name, position);
			}
			if (!exactly(argument.t, type -> classPath(type) == className)) {
				PluginErrors.NullableValue.fail(parameter + " has type `" + shownType + "`, which may be null", shownType, className, position);
			}
			for (setting in settings) {
				if (setting.className == className) {
					PluginErrors.SettingsClassTwice.fail(parameter + " takes `" + className + "` a second time, after `" + setting.name + "`", argument.name,
						display, position);
				}
			}
			settings.push({name: argument.name, className: className});
		}
		return settings;
	}

	/** A hook callback's result: `Void` for an action, the filtered value's type for a filter. `role` is as for checkParameters. */
	static function checkResult(result:Type, contract:HookContract, role:String, display:String, position:Position, markupLane:Bool):PluginHookValue {
		final subject = role + " `" + display + "`";
		final markup = isServerMarkup(result);
		final pack = markupPackage();
		if (markupLane && !markup && pack != null) {
			final returned = PluginError.typeText(result);
			PluginErrors.CallbackInMarkupPackage.fail(subject + " is in the markup package `" + pack + "`, but returns `" + returned + "`, not `ServerMarkup`",
				display, pack, position);
		}
		if (!contract.isFilter) {
			if (!isVoid(result)) {
				PluginErrors.IgnoredResult.fail(subject + " returns `" + PluginError.typeText(result) + "`, which WordPress ignores", display, position);
			}
			return HookVoid;
		}
		final expected = PluginError.typeText(contract.result);
		final filters = "`" + contract.name + "` filters " + article(expected) + " `" + expected + "`";
		if (isVoid(result)) {
			PluginErrors.FilterResultType.fail(subject + " returns `Void`, but " + filters, display, expected, position);
		}
		if (markup) {
			if (!markupLane) {
				PluginErrors.MarkupOutsidePackage.fail(subject + " returns `ServerMarkup`, but is outside the markup package", display,
					pack ?? defaultMarkupPackage(), position);
			}
			if (!isString(contract.result)) {
				PluginErrors.FilterResultType.fail(subject + " returns `ServerMarkup`, but " + filters + ", and `ServerMarkup` can replace only a `String`",
					display, expected, position);
			}
			return HookMarkup;
		}
		final type = nativeType(result, type -> subject + " returns `" + type + "`", display, position);
		if (!Context.unify(result, contract.result)) {
			PluginErrors.FilterResultType.fail(subject + " returns `" + PluginError.typeText(result) + "`, but " + filters, display, expected, position);
		}
		return type;
	}

	/** The markup package that the entry point's package would have, `<entry package>.markup`, for a build that names none. */
	static function defaultMarkupPackage():String {
		final local = Context.getLocalClass();
		return (local == null ? [] : local.get().pack).concat(["markup"]).join(".");
	}

	/**
		The closed Haxe value types the generated public PHP adapter can
		declare natively. `has` gives the report its subject and the type it
		found, such as "`Hook.filter` callback `Site.title` returns `Float`";
		`owner` is the method or declaration whose types to write; `mayBePost`
		is whether the report offers a `HookPost`, which only some arguments
		of a hook can be.
	**/
	static function nativeType(type:Type, has:String->String, owner:String, position:Position, mayBePost:Bool = false):PluginHookValue {
		if (isServerMarkup(type)) {
			PluginErrors.MarkupParameter.fail(has("ServerMarkup") + ", but any plugin can pass any string to a hook", position);
		}
		return switch type {
			case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				PluginErrors.NullableValue.fail(has(PluginError.typeText(type)) + ", which may be null", PluginError.typeText(type),
					PluginError.typeText(inner), position);
			case TMono(reference):
				final bound = reference.get();
				bound == null ? PluginErrors.TypeNotKnown.fail(noWrittenType(has(PluginError.typeText(type))), owner,
					position) : nativeType(bound, has, owner, position, mayBePost);
			case TLazy(resolve):
				nativeType(resolve(), has, owner, position, mayBePost);
			case TType(_, _):
				switch Context.follow(type) {
					// A record is reported by its name, such as `Post`, not by its fields.
					case TAnonymous(_): unsupportedType(type, has, position, mayBePost);
					case _: nativeType(Context.follow(type, true), has, owner, position, mayBePost);
				}
			case TInst(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "String"):
				HookString;
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Int"):
				HookInt;
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Bool"):
				HookBool;
			case TAbstract(_, []) if (hookValueType(type) == HookWpPost):
				HookWpPost;
			case _:
				unsupportedType(type, has, position, mayBePost);
		};
	}

	static function unsupportedType<T>(type:Type, has:String->String, position:Position, mayBePost:Bool):T {
		return PluginErrors.UnsupportedValueType.fail(has(PluginError.typeText(type)) + ", which the generated PHP cannot pass", PluginError.typeText(type),
			passedTypes(mayBePost ? ["`HookPost`"] : null), position);
	}

	/**
		`described`, a report's "... has type `T`" or "... returns `T`" of a
		type that Haxe has not inferred, such as `Unknown<0>`, as "... has no
		written type" or "... has no written return type".
	**/
	static function noWrittenType(described:String):String {
		final hasType = ~/ has type `[^`]*`$/;
		if (hasType.match(described)) {
			return hasType.matchedLeft() + " has no written type";
		}
		final returns = ~/ returns `[^`]*`$/;
		return returns.match(described) ? returns.matchedLeft() + " has no written return type" : described;
	}

	/** The value types that nativeType admits, for a fix: "`String`, `Int` or `Bool`". */
	static function passedTypes(?more:Array<String>):String {
		return listed([for (value in [HookString, HookInt, HookBool]) "`" + value + "`"].concat(more ?? []), "or");
	}

	/** `items` in one phrase: `a`, `a and b`, or `a, b and c`, with `conjunction` in place of "and". */
	static function listed(items:Array<String>, conjunction:String):String {
		if (items.length < 2) {
			return items.join("");
		}
		return items.slice(0, items.length - 1).join(", ") + " " + conjunction + " " + items[items.length - 1];
	}

	/** "a" or "an" before `word`, by its first letter. */
	static function article(word:String):String {
		return "AEIOUaeiou".indexOf(word.charAt(0)) >= 0 ? "an" : "a";
	}

	static function isVoid(type:Type):Bool {
		return switch Context.follow(type) {
			case TAbstract(reference, []): reference.get().pack.length == 0 && reference.get().name == "Void";
			case _: false;
		};
	}

	static function constantPriority(expression:Expr):Int {
		final written = PluginError.quote(ExprTools.toString(expression));
		// A priority of another type, such as `"late"`, is the same mistake as one that is not a constant, not Haxe's "should be Priority".
		final type = Context.typeof(expression);
		if (!Context.unify(type, Context.getType("wordpresshx.WordPress.Priority"))) {
			final shown = PluginError.typeText(type);
			PluginErrors.PriorityNotConstant.fail("Hook priority `" + written + "` is " + article(shown) + " `" + shown + "`, not an `Int` or a `Priority`",
				written, expression.pos);
		}
		final typed = Context.typeExpr({expr: ECheckType(expression, macro :wordpresshx.WordPress.Priority), pos: expression.pos});
		final value = constantInt(typed);
		if (value == null) {
			PluginErrors.PriorityNotConstant.fail("Hook priority `" + written + "` is not a constant that wphx can read while it builds", written,
				expression.pos);
		}
		return value;
	}

	static function constantInt(expression:TypedExpr):Null<Int> {
		return switch expression.expr {
			case TConst(TInt(value)): value;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null) | TBlock([inner]): constantInt(inner);
			case TUnop(OpNeg, false, inner):
				final value = constantInt(inner);
				value == null ? null : -value;
			case _: null;
		};
	}

	static function unwrap(expression:TypedExpr):TypedExpr {
		return switch expression.expr {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): unwrap(inner);
			case _: expression;
		};
	}

	static function isNullLiteral(expression:Expr):Bool {
		return switch expression.expr {
			case EConst(CIdent("null")): true;
			case _: false;
		};
	}

	/**
		Whether a declaration's argument is left out of the macro call. Haxe
		passes a left-out optional argument of a macro as the literal `null`
		at the call's own position; a `null` that the author wrote has its own
		position, and the checks of that argument report it as they report any
		other value.
	**/
	static function isOmitted(argument:Null<Expr>):Bool {
		if (argument == null) {
			return true;
		}
		if (!isNullLiteral(argument)) {
			return false;
		}
		final written = Context.getPosInfos(argument.pos);
		final call = Context.getPosInfos(Context.currentPos());
		return written.file == call.file && written.min == call.min && written.max == call.max;
	}

	/**
		Refuse a declaration called without any of `arguments` (`isOmitted`),
		with `example` as the fix. Every argument of a declaration is optional in its macro's
		signature only: Haxe refuses a macro call that lacks a required
		argument before the macro runs, with "Not enough arguments", so an
		editor could not complete an entry that is still being typed, nor
		answer about any other entry while one is incomplete. The build reports
		each argument that is still missing with its own code.
	**/
	static function refuseEmptyCall(label:String, arguments:Array<Null<Expr>>, example:String):Void {
		if (Lambda.exists(arguments, argument -> !isOmitted(argument))) {
			return;
		}
		PluginErrors.DeclarationWithoutArguments.fail("`" + label + "` is called without arguments", example, Context.currentPos());
	}

	static function isApiType(module:String, name:String, expected:String):Bool {
		return module == "wordpresshx.WordPress" && name == expected;
	}

	static function contractSignature(contract:HookContract):String {
		return "(" + [
			for (argument in contract.arguments)
				argument.name + ":" + PluginError.typeText(argument.t)
		].join(", ") + ")";
	}

	static function count(value:Int, noun:String):String {
		return value + " " + noun + (value == 1 ? "" : "s");
	}

	/** A Haxe method as `<class>.<method>`. */
	static function qualified(method:{final className:String; final methodName:String;}):String {
		return method.className + "." + method.methodName;
	}

	static function validate(values:Map<String, String>, defaultNamespace:String, position:Position):Void {
		for (name in ["name", "description", "author", "license"]) {
			final value = required(values, name, position);
			if (!PluginPlanRules.safeHeaderValue(value)) {
				PluginErrors.UnsafeHeaderValue.fail("`" + name + "` " + headerRule(value), name, position);
			}
			if (!PluginPlanRules.printableAscii(value)) {
				final character = firstNonAscii(value);
				PluginErrors.HeaderValueNotAscii.fail("`"
					+ name
					+ "` has the character `"
					+ character
					+ "`, which WordPressHx does not write into a plugin header yet", character, name,
					position);
			}
		}
		final version = required(values, "version", position);
		if (!PluginPlanRules.validVersion(version)) {
			PluginErrors.InvalidVersion.fail("`version` is `" + PluginError.quote(version) + "`, not a version such as `1.2.0`", position);
		}
		final namespace = required(values, "namespace", position);
		if (!PhpTargetRules.validNamespace(namespace)) {
			PluginErrors.InvalidPhpNamespace.fail("`namespace` `" + PluginError.quote(namespace) + "` " + namespaceRule(namespace),
				suggestedNamespace(namespace, defaultNamespace), position);
		}
	}

	/**
		Make Haxe type every module of the project's source and test roots
		again in this compile, as a compile without a server does; the standard
		library, this API and the SDK libraries stay cached. wphx passes this
		macro to its typing compile, settings check, private PHP compile and
		editor compiles, with the roots in `wordpress-hx-source-roots` and
		`wordpress-hx-test-roots`.

		A compile server (`haxe --wait`) reuses the typed module of a file
		whose modification time has not changed, and Haxe 4.3.7 reads that
		time in whole seconds, so a file saved twice within one second would
		keep its first content. Typing the project's modules again also runs
		their macros again: `WordPress.plugin` writes the plugin plan while
		Haxe types the entry point, and `markupLane` makes the markup
		package's classes extern after typing, which a cached class would keep.
		In an editor compile, `WordPress.plugin` collects the registrations
		that `EditorEntry` replays, and the Gutenberg block builder writes the
		block plan and each `block.json` only for the blocks typed in that
		compile.
	**/
	public static function retypeProjectSources():Void {
		final files:Array<String> = [];
		for (define in ["wordpress-hx-source-roots", "wordpress-hx-test-roots"]) {
			final roots = Context.definedValue(define);
			for (root in (roots == null || roots.length == 0 ? [] : roots.split(","))) {
				if (FileSystem.exists(root) && FileSystem.isDirectory(root)) {
					collectModuleFiles(root, files);
				}
			}
		}
		retypeFiles(files);
	}

	/**
		Turn on Haxe's null safety (`Loose`) for every type in the project's
		source roots, in the typing compile and in the editor compiles, since
		the typing compile sees the editor package as stubs. Haxe itself lets a
		`Null<T>` stand where a `T` is asked for, so one missing value in one
		record that a loader returns, such as `Posts.renderedContent` of a post
		with a password, left the whole block empty at run time, and one in a
		route's answer gave a 500. Now that place is a compile error.

		The tests are not checked: a null fails there by itself. The compile of
		`wphx test` counts the test roots as source roots, so it does without
		the check; `wphx check`, `build` and `dev` check the same source code. A
		class with its own `@:nullSafety` keeps it, except on the interpreter and
		Node in `wphx test` (`TestExterns`).

		Haxe compares the path part by part and takes in what is below it: the
		other types of the module and, for `acme.api`, the package. The name
		of a module starts with a capital letter and that of a package with a
		small one, so only a file that is no module, such as `acme/api.hx` or
		`import.hx`, could name a package, which can be one of a library or the tests.

		That check lets a null join a text, as in `"On " + value`, and does not
		follow some code that Haxe inlines, so `NullCopies` shows it those
		places of the same modules in another form.

		Haxe also runs the check for an editor's diagnostics request, but its
		answer lacks these errors, so `EditorNullErrors` adds them there.
	**/
	public static function requireNullSafety():Void {
		if (Context.defined("wordpress-hx-test-classes")) {
			return;
		}
		final modules:Map<String, Bool> = [];
		for (root in (Context.definedValue("wordpress-hx-source-roots") ?? "").split(",")) {
			if (root.length == 0 || !FileSystem.exists(root) || !FileSystem.isDirectory(root)) {
				continue;
			}
			final files:Array<String> = [];
			collectModuleFiles(root, files);
			final start = haxe.io.Path.addTrailingSlash(root).length;
			for (file in files) {
				if (~/^_*[A-Z]/.match(haxe.io.Path.withoutDirectory(file))) {
					final module = haxe.io.Path.withoutExtension(file.substr(start)).split("/").join(".");
					Compiler.addGlobalMetadata(module, "@:nullSafety(Loose)");
					modules[module] = true;
				}
			}
		}
		// A request for the usages of a name would list the copies' too.
		if (!isDisplayRequest()) {
			NullCopies.check(modules);
			if (Context.defined(IDE_DEFINE)) {
				EditorNullErrors.show(modules);
			}
		}
	}

	/**
		Make Haxe type these files again in this compile; in a compile without
		a server this changes nothing. Each file is named as wphx wrote its
		root on the class path and as an absolute and a resolved path (macOS
		reaches temporary directories through the /var symbolic link), as
		reflaxe.php's CompilerInit does.
	**/
	static function retypeFiles(files:Array<String>):Void {
		final spellings:Array<String> = [];
		for (file in files) {
			for (spelling in [file, FileSystem.absolutePath(file), FileSystem.fullPath(file)]) {
				if (spellings.indexOf(spelling) < 0) {
					spellings.push(spelling);
				}
			}
		}
		CompilationServer.invalidateFiles(spellings);
	}

	static function collectModuleFiles(directory:String, files:Array<String>):Void {
		final names = FileSystem.readDirectory(directory);
		names.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		for (name in names) {
			final path = haxe.io.Path.join([directory, name]);
			if (FileSystem.isDirectory(path)) {
				collectModuleFiles(path, files);
			} else if (StringTools.endsWith(name, ".hx")) {
				files.push(path);
			}
		}
	}

	static function registerWriter(position:Position):Void {
		if (writerRegistered) {
			return;
		}
		writerRegistered = true;
		Context.onAfterTyping(_ -> {
			final plugin = collected;
			if (plugin == null) {
				PluginErrors.WordPressHxDefect.fail("`WordPress.plugin` finished typing without recording the plugin", position);
			}
			final output = requiredDefine("wordpress-hx-plan-output", position);
			File.saveContent(output, PluginPlanCodec.write(plugin) + "\n");
		});
	}

	static function portablePath(path:String):String {
		return path.split("\\").join("/");
	}

	/** A file or directory path made absolute against the compiler's working directory, with forward slashes. */
	static function absolutePath(path:String):String {
		return haxe.io.Path.removeTrailingSlashes(portablePath(sys.FileSystem.absolutePath(path)));
	}

	static function sourceLocation(position:Position):PluginSourceRange {
		final info = Context.getPosInfos(position);
		final source = File.getContent(info.file);
		final start = lineColumn(source, info.min);
		final end = lineColumn(source, info.max);
		return {
			path: portablePath(info.file),
			startLine: start.line,
			startColumn: start.column,
			endLine: end.line,
			endColumn: end.column
		};
	}

	static function lineColumn(source:String, offset:Int):{line:Int, column:Int} {
		var line = 1;
		var column = 1;
		final bounded = offset < 0 ? 0 : offset > source.length ? source.length : offset;
		for (index in 0...bounded) {
			if (source.charCodeAt(index) == 10) {
				line++;
				column = 1;
			} else {
				column++;
			}
		}
		return {line: line, column: column};
	}

	static function upperFirst(value:String):String {
		return value.substr(0, 1).toUpperCase() + value.substr(1);
	}

	static function requiredDefine(name:String, position:Position):String {
		final value = Context.definedValue(name);
		if (value == null || value.length == 0) {
			PluginErrors.NotBuiltByWphx.fail("Haxe was started without `" + name + "`, a value that wphx passes to it", position);
		}
		return value;
	}

	/** Every option of `WordPress.plugin`: the plugin header values, then the declarations. */
	static function pluginOptions():Array<String> {
		return [
			"name",
			"description",
			"version",
			"author",
			"license",
			"updateUri",
			"namespace",
			"restNamespace",
			"settings",
			"postTypes",
			"taxonomies",
			"notices",
			"adminPages",
			"hooks",
			"routes",
			"blocks",
			"editor",
			"externPhp"
		].concat(LIFECYCLE_OPTIONS);
	}

	/** An `updateUri` to show as an example: the plugin's slug on an example update server. */
	static function exampleUpdateUri():String {
		return "https://updates.example.com/" + Context.definedValue("wordpress-hx-project-id") + "/";
	}

	/** Which rule of a plugin slug `slug` breaks: lowercase words of letters and digits joined by single hyphens. */
	static function slugRule(slug:String):String {
		if (slug.length == 0) {
			return "is empty";
		}
		for (index in 0...slug.length) {
			final character = slug.charAt(index);
			if (character >= "A" && character <= "Z") {
				return "has the capital letter `" + character + "`";
			}
			if (!(character >= "a" && character <= "z") && !(character >= "0" && character <= "9") && character != "-") {
				return "has the character `" + PluginError.quote(character) + "`";
			}
		}
		return StringTools.startsWith(slug, "-") ? "starts with a hyphen" : StringTools.endsWith(slug, "-") ? "ends with a hyphen" : "has two hyphens in a row";
	}

	/** `slug` as a plugin slug: its words of letters and digits, lowercase, joined by hyphens. */
	static function suggestedSlug(slug:String):String {
		final words = [for (word in ~/[^a-z0-9]+/g.split(slug.toLowerCase())) if (word.length > 0) word];
		return words.length == 0 ? "my-plugin" : words.join("-");
	}

	/** Which rule of a plugin header value `value` breaks (PluginPlanRules.safeHeaderValue). */
	static function headerRule(value:String):String {
		if (value.length == 0) {
			return "is empty";
		}
		if (StringTools.ltrim(value) != value) {
			return "starts with a space";
		}
		return StringTools.rtrim(value) != value ? "ends with a space" : "contains `*/`";
	}

	/** The first character of `value` outside printable ASCII, as a one-line diagnostic shows it. */
	static function firstNonAscii(value:String):String {
		for (index in 0...value.length) {
			final code = value.charCodeAt(index);
			if (code < 0x20 || code > 0x7e) {
				return PluginError.quote(value.charAt(index));
			}
		}
		return "";
	}

	/**
		Which rule of a PHP namespace `namespace` breaks: capitalized PHP names
		joined by single backslashes, none of them a word that PHP reserves
		(`PhpTargetRules.validNamespace`).
	**/
	static function namespaceRule(namespace:String):String {
		if (namespace.length == 0) {
			return "is empty";
		}
		for (index in 0...namespace.length) {
			final character = namespace.charAt(index);
			if (!~/^[A-Za-z0-9_\\]$/.match(character)) {
				return "has the character `" + PluginError.quote(character) + "`";
			}
		}
		if (StringTools.startsWith(namespace, "\\")) {
			return "starts with a backslash";
		}
		if (StringTools.endsWith(namespace, "\\")) {
			return "ends with a backslash";
		}
		for (part in namespace.split("\\")) {
			if (part.length == 0) {
				return "has two backslashes in a row";
			}
			if (!~/^[A-Z_]/.match(part)) {
				return "has the part `" + part + "`, which does not start with a capital letter or `_`";
			}
		}
		for (part in namespace.split("\\")) {
			if (PhpTargetRules.reservedWord(part)) {
				return "has the part `" + part + "`, a word that PHP reserves";
			}
		}
		return PhpTargetRules.reservedPart(namespace) != null ? "is a name that PHP does not accept for a whole namespace" : "is not a PHP namespace";
	}

	/**
		`namespace` as a PHP namespace: its names, without other characters,
		as `PhpTargetRules.namespaceOf` writes them (capitalized, `_` after a
		word that PHP reserves); `defaultNamespace` when nothing is left.
	**/
	static function suggestedNamespace(namespace:String, defaultNamespace:String):String {
		final words = [
			for (part in namespace.split("\\")) {
				final name = ~/[^A-Za-z0-9_]/g.replace(part, "");
				if (name.length > 0) {
					name;
				}
			}
		];
		return words.length == 0 ? defaultNamespace : PhpTargetRules.namespaceOf(words);
	}

	static function required(values:Map<String, String>, name:String, position:Position):String {
		final value = values.get(name);
		if (value == null) {
			PluginErrors.WordPressHxDefect.fail("`WordPress.plugin` has no value for its header field `" + name + "`", position);
		}
		return value;
	}
	#end
}
