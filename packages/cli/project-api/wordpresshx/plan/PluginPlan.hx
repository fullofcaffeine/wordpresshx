package wordpresshx.plan;

/**
	What `WordPress.plugin` collected at compile time, as the macro writes it
	and `wphx` reads it back (`PluginPlanCodec` defines the JSON once for
	both directions).

	The plan describes WordPress semantics: hooks, REST routes, settings,
	post types, blocks, and admin notices. It names no PHP construct, so another emitter can
	read it. The only target-specific values are the `php` options, which
	only the PHP emitter reads.
**/
typedef PluginPlan = {
	final slug:String;
	final profile:String;
	final name:String;
	final description:String;
	final version:String;
	final author:String;
	final license:String;

	/** `"false"` unless the declaration names the plugin's own update server. */
	final updateUri:String;

	final php:PluginPhpOptions;
	final location:PluginSourceRange;

	/**
		The contracts the project declared with `Hook.declareAction` and
		`Hook.declareFilter` for the hooks it registers that have no reviewed
		contract, one per hook name, in first-registration order.
	**/
	final hookContracts:Array<PluginHookContract>;

	/** Native add_action/add_filter registrations, in declared order. */
	final hooks:Array<PluginHook>;

	/** Native register_rest_route registrations, in declared order. */
	final routes:Array<PluginRoute>;

	final settingsPages:Array<PluginSettingsPage>;

	/**
		The custom post types, in declared order, each with its post meta:
		WordPress registers them in this order on `init`.
	**/
	final postTypes:Array<PluginPostType>;

	/**
		The custom taxonomies, in declared order, each attached to post types:
		WordPress registers them in this order on `init`, before the post
		types.
	**/
	final taxonomies:Array<PluginTaxonomy>;

	/** The Gutenberg blocks, in declared order: WordPress registers them, and the editor script registers their views, in this order. */
	final blocks:Array<PluginBlock>;

	/**
		What the editor script adds to the block editor besides blocks, in
		declared order: sidebars, data stores, and functions it calls when it
		loads. A plugin with any of these enqueues its editor script in every
		block editor.
	**/
	final editor:Array<PluginEditorExtension>;

	/** What runs when a site owner activates, deactivates, or deletes the plugin. */
	final lifecycle:PluginLifecycle;

	/**
		The admin notices, in declared order: WordPress shows each one that
		has a message with `wp_admin_notice()` on the `admin_notices` action,
		in this order.
	**/
	final notices:Array<PluginAdminNotice>;

	/** The admin pages whose body is server HXX, in declared order, each with the actions its forms run. */
	final adminPages:Array<PluginAdminPage>;

	/**
		The PHP files that declare the functions and classes of other plugins
		that the plugin's externs name, each by its path from the project
		root, which may start with `../`. Only the check of the generated PHP
		reads them.
	**/
	final externPhp:Array<String>;
}

/**
	The plugin's activation, deactivation, and uninstall behavior.

	The callbacks are hook callbacks of the private runtime that return
	`HookVoid`. WordPress tells an activation callback whether the plugin is
	activated for the whole network, and a deactivation callback whether it
	is deactivated for the whole network: each callback takes that `HookBool`
	value or nothing, then optionally settings objects. The uninstall
	callback takes nothing.

	The options that uninstalling deletes are not listed here: they are the
	options of the plugin's settings (`settingsPages`), unless
	`keepDataOnUninstall` is true.
**/
typedef PluginLifecycle = {
	final activate:Null<PluginHookCallback>;
	final deactivate:Null<PluginHookCallback>;

	/** Runs once per site, before that site's options are deleted. */
	final uninstall:Null<PluginHookCallback>;

	/** True when uninstalling keeps the settings options; false when it deletes them on every site. */
	final keepDataOnUninstall:Bool;
}

/** Options that only the PHP emitter reads. */
typedef PluginPhpOptions = {
	/** The relative PHP namespace of the plugin's generated classes, such as `Recipe\Cards`. */
	final namespace:String;
}

/** Where a declaration or method is written: a project-relative path with `/` separators and a 1-based range. */
typedef PluginSourceRange = {
	final path:String;
	final startLine:Int;
	final startColumn:Int;
	final endLine:Int;
	final endColumn:Int;
}

enum abstract PluginHookKind(String) to String {
	final Action = "action";
	final Filter = "filter";
}

/**
	A hook contract that the project declared: the arguments that the code
	firing the hook passes, as the declaration names and types them
	(`ContractString`, `ContractInt`, `ContractBool`, or `ContractPost`). A
	filter's first argument is the filtered value, never a post, so its callbacks return that type; an action's callbacks
	return `HookVoid`.

	The contracts of `PostTypes.saved` and `PostTypes.restSaved` also hold
	the arguments that callbacks do not take, in their places
	(`ContractSkipped`), and a `WP_Post` that a callback takes as its ID
	(`ContractPostId`), so that the adapter knows each argument's place: a
	callback takes the arguments that are not `ContractSkipped`, in order,
	the first of them or more. A registration of `PostTypes.afterSave` has
	no contract here: its arguments are `PluginPlanRules.AFTER_SAVE_HOOK_ARGUMENTS`
	(`PluginHook.postType`).
**/
typedef PluginHookContract = {
	final kind:PluginHookKind;
	final hookName:String;
	final parameters:Array<PluginContractParameter>;
}

/** One argument of a hook contract: its name and what the code firing the hook passes there. */
typedef PluginContractParameter = {
	final name:String;
	final type:PluginContractValue;
}

/**
	What a hook passes at one place of its contract: a value that a callback
	takes with the Haxe type of the same name, or, only in the arguments of
	`PostTypes.saved`, `PostTypes.restSaved` and `PostTypes.afterSave`
	(`PluginPlanRules.SAVED_HOOK_ARGUMENTS`,
	`PluginPlanRules.REST_SAVED_HOOK_ARGUMENTS`,
	`PluginPlanRules.AFTER_SAVE_HOOK_ARGUMENTS`), an argument that no
	callback takes, a `WP_Post` that a callback takes as its post ID, or a
	`WP_Post` whose post type the adapter checks.
**/
enum abstract PluginContractValue(String) to String {
	final ContractString = "String";
	final ContractInt = "Int";
	final ContractBool = "Bool";

	/**
		A `WP_Post` that a callback takes as a `HookPost`: the adapter checks
		that it is a `WP_Post` with an ID from 1 to 2147483647 and passes a
		copy of its values.
	**/
	final ContractPost = "WP_Post";

	/**
		An argument that no callback takes, such as the `WP_Post` that
		`save_post_<type>` passes between the post ID and the update flag:
		the adapter receives it, so that it receives the arguments after it,
		and passes it to no callback.
	**/
	final ContractSkipped = "Skipped";

	/**
		A `WP_Post` of which a callback takes the post's ID as an `Int`: the
		adapter checks that it is a `WP_Post` with an ID from 1 to 2147483647
		and passes the ID.
	**/
	final ContractPostId = "PostId";

	/**
		A `WP_Post` that no callback takes, which the adapter receives on
		every call to compare its `post_type` with the registration's
		`PluginHook.postType`: for a post of another type it skips the
		callback without a report. Only in
		`PluginPlanRules.AFTER_SAVE_HOOK_ARGUMENTS`, which no contract of a
		plan holds.
	**/
	final ContractPostOfType = "PostOfType";

	/** Every value, in declaration order. */
	public static final ALL:Array<PluginContractValue> = [
		ContractString,
		ContractInt,
		ContractBool,
		ContractPost,
		ContractSkipped,
		ContractPostId,
		ContractPostOfType
	];
}

/** One native add_action/add_filter registration. */
typedef PluginHook = {
	final kind:PluginHookKind;
	final hookName:String;
	final priority:Int;
	final callback:PluginHookCallback;

	/**
		The post type whose saves alone run the callback, for a registration
		of `PostTypes.afterSave` on `wp_after_insert_post`
		(`PluginPlanRules.AFTER_SAVE_HOOK`), which WordPress fires after it
		saves a post of any type: a post type of the plugin, `post` or `page`.
		The hook passes the callback's adapter
		`PluginPlanRules.AFTER_SAVE_HOOK_ARGUMENTS`. Null for every other
		registration.
	**/
	final postType:Null<String>;
}

/** A compiler-resolved public static Haxe method that a generated adapter calls. */
typedef PluginHookCallback = {
	final className:String;
	final methodName:String;

	/** The values WordPress passes: the leading hook arguments the callback takes, or a sanitize callback's submitted value. */
	final parameters:Array<PluginHookParameter>;

	/** The settings objects the callback takes after `parameters`, in order; empty for a sanitize callback. */
	final settings:Array<PluginSettingsParameter>;

	final returnType:PluginHookValue;
	final location:PluginSourceRange;
}

/** One required, natively typed parameter of a method that a generated adapter calls. */
typedef PluginHookParameter = {
	final name:String;
	final type:PluginHookValue;
}

/**
	A parameter that receives a settings object: an instance of one settings
	class of the plugin (`PluginSettingsPage.className`), which the generated
	adapter builds from the stored value of each of its settings.
**/
typedef PluginSettingsParameter = {
	final name:String;
	final className:String;
}

/** The closed Haxe value types that a generated adapter can declare, named as Haxe writes them. */
enum abstract PluginHookValue(String) to String {
	final HookString = "String";
	final HookInt = "Int";
	final HookBool = "Bool";
	final HookVoid = "Void";

	/** A `HookPost`, made of the `WP_Post` that WordPress passes. Only a parameter of a hook callback outside the markup package. */
	final HookWpPost = "WP_Post";

	/**
		`ServerMarkup` returned by a callback of the markup package, which
		reflaxe.php compiled with server HXX. WordPress receives it as the
		already escaped string. Never a parameter type: a caller can pass any
		string.
	**/
	final HookMarkup = "ServerMarkup";

	/** Every value, in declaration order. */
	public static final ALL:Array<PluginHookValue> = [HookString, HookInt, HookBool, HookVoid, HookWpPost, HookMarkup];
}

/** One REST route: the HTTP method it serves, its path, who may call it, and the method that serves it. */
typedef PluginRoute = {
	final method:PluginRouteMethod;
	final namespace:String;
	final path:String;
	final permission:PluginRoutePermission;
	final handler:PluginRouteHandler;

	/** What the route adds as a WordPress ability; null, and left out of the JSON, for a route that is not one. */
	final ?ability:PluginAbility;
}

/**
	A route that WordPress code and AI agents may also call as an ability,
	registered with `wp_register_ability`. Its input, its answer, its
	permission and whether it only reads are the route's own; this holds only
	what the route does not say.
**/
typedef PluginAbility = {
	/** The name after the plugin's slug and `/`: lowercase words joined by hyphens, such as `find-todo`. */
	final name:String;

	/** The label and the description, by which a person or an agent chooses the ability; the generated plugin translates both. */
	final label:String;

	final description:String;

	/** Whether WordPress lists and runs the ability under `/wp-abilities/v1`. */
	final showInRest:Bool;

	/** Whether the MCP adapter's default server offers the ability to agents. */
	final showInMcp:Bool;

	/** What the author said about a write; null when the author said nothing. */
	final destructive:Null<Bool>;

	final idempotent:Null<Bool>;
}

/**
	The HTTP method of one REST route. WordPress calls a route only for a
	request with its method, so two routes with one path and different
	methods are both reachable.
**/
enum abstract PluginRouteMethod(String) to String {
	final RouteGet = "GET";
	final RoutePost = "POST";
	final RoutePut = "PUT";
	final RoutePatch = "PATCH";
	final RouteDelete = "DELETE";

	/** Every method, in declaration order. */
	public static final ALL:Array<PluginRouteMethod> = [RouteGet, RoutePost, RoutePut, RoutePatch, RouteDelete];
}

/** Who may call one REST route; WordPress requires every route to decide. */
enum PluginRoutePermission {
	/** Anyone may call the route. */
	RoutePublic;

	/** Only users who have this capability. */
	RouteCapability(name:String);
}

/** A compiler-resolved public static Haxe method that serves one or more REST routes. */
typedef PluginRouteHandler = {
	final className:String;
	final methodName:String;

	/** The route's path values, typed `HookInt` or `HookString`, in handler order. */
	final parameters:Array<PluginHookParameter>;

	/**
		The fields of the query values record that the handler takes as its
		parameter `query`, after its path values, in declaration order; null
		when it takes none. A route of any method may have one.
	**/
	final query:Null<Array<PluginQueryField>>;

	/**
		The fields of the JSON body record that the handler takes as its
		parameter `body`, after its path values and its query values, in
		declaration order; null when it takes no body. Only a route that is
		not `GET` has one.
	**/
	final body:Null<Array<PluginBodyField>>;

	/** The settings objects the handler takes after its path values, its query values and its body, in order. */
	final settings:Array<PluginSettingsParameter>;

	/** The JSON value the handler returns: a record or an array. */
	final response:PluginResponse;

	/** Whether the handler returns `Null<Record>`: the route answers 404 Not Found when it returns null. */
	final nullable:Bool;

	final location:PluginSourceRange;
}

/**
	The JSON value that a route handler returns, which the generated adapter
	checks before WordPress sends it. The handler's own result is a record or
	an array; the values inside it may be any of these.
**/
enum PluginResponse {
	/** A string, an integer, or a boolean: `HookString`, `HookInt`, or `HookBool`. */
	ResponseValue(type:PluginHookValue);

	/**
		An enum abstract over `String`, sent as its value: one of `values`,
		the abstract's constants in declaration order, each once. The adapter
		answers 500 for any other string.
	**/
	ResponseStringEnum(values:Array<String>);

	/** An enum abstract over `Int`, sent as its value: one of `values`, as for `ResponseStringEnum`. */
	ResponseIntEnum(values:Array<Int>);

	/**
		A post's rendered content, a `RenderedContent`, only in a loader's result.
		Markup prints it as it is, so the generated adapter filters each one that
		`Posts.renderedContent` did not make in the same request
		(`PluginLoaderAdapter.renderedMethod`). A route answers it as a string.
	**/
	ResponseRenderedContent;

	/**
		A URL that markup writes into `href` or `src`, a `ValidatedUrl`, only
		in a loader's result. The generated adapter checks each one with the
		rule of `Url.literal` (`PluginLoaderAdapter.urlMethod`).
	**/
	ResponseUrl;

	/** An object with these fields, in declaration order; never empty, because PHP would send an empty array as `[]`. */
	ResponseRecord(fields:Array<PluginResponseField>);

	/** An array whose items all have this type. */
	ResponseList(item:PluginResponse);
}

/** One field of a record in a route response. */
typedef PluginResponseField = {
	final name:String;
	final type:PluginResponse;
}

/**
	One field of a route's JSON body record. Its value has one of the JSON
	shapes of an answer (`PluginResponse`), which the generated adapter
	decodes and checks before the handler runs.
**/
typedef PluginBodyField = {
	final name:String;
	final type:PluginResponse;

	/** Whether the request may leave the field out or send null; the handler then reads null. */
	final optional:Bool;
}

/**
	One field of a route's query values record: a value that the query
	string sends under the field's name. WordPress checks and converts it
	with the route's `args` schema before the route runs, and the generated
	adapter checks it again.
**/
typedef PluginQueryField = {
	final name:String;

	/** `ResponseValue` of `HookString`, `HookInt` or `HookBool`, `ResponseStringEnum` or `ResponseIntEnum`. */
	final type:PluginResponse;

	final presence:PluginQueryPresence;
}

/** What the handler reads for a query value that the request leaves out. */
enum PluginQueryPresence {
	/** Nothing: the request must send it, and WordPress answers 400 `rest_missing_callback_param` without it. */
	QueryRequired;

	/** Null: the field is optional (`?name` or `@:optional`). */
	QueryOptional;

	/** This value, from the field's `@:default`, which the route also registers as WordPress's `default`. */
	QueryDefault(value:PluginQueryDefault);
}

/** The default of a query value, of the field's type: an enum abstract's default is one of its constants' values. */
enum PluginQueryDefault {
	DefaultString(value:String);
	DefaultInt(value:Int);
	DefaultBool(value:Bool);
}

/** One admin page under the WordPress Settings menu, saved through the Settings API. */
typedef PluginSettingsPage = {
	/** The settings class whose fields are the page's settings, such as `recipe.cards.CardSettings`. */
	final className:String;

	/** The menu slug, which is also the settings group. */
	final slug:String;

	final title:String;
	final menuTitle:String;

	/** The capability WordPress checks before it shows the page and before options.php saves it. */
	final capability:String;

	final settings:Array<PluginSetting>;

	/**
		The markup-package function the page prints between its heading and
		its form, or null. It takes the page's settings object, then the
		result of `introLoader` when the page has one, and returns
		ServerMarkup.
	**/
	final intro:Null<PluginHookCallback>;

	/** The private-runtime function whose result the intro takes after the settings object, or null. */
	final introLoader:Null<PluginLoader>;

	final location:PluginSourceRange;
}

/** One WordPress option registered with register_setting and shown as a field on its settings page. */
typedef PluginSetting = {
	/** The field of the settings class that holds the setting. */
	final field:String;

	/** The option name for get_option and the form field name. */
	final name:String;

	/** True when `@:option` gives `name`; otherwise it is the option prefix and `field` in snake case. */
	final namedOption:Bool;

	/** The field label. */
	final label:String;

	/** A text field or a checkbox, with the value of an option that was never saved: the field's initializer. */
	final kind:PluginSettingKind;

	/**
		The typed Haxe method WordPress calls through sanitize_option before
		it stores a value of the setting's type, `(value:T) -> T`, or null to
		store that value as it is.
	**/
	final sanitize:Null<PluginHookCallback>;

	final location:PluginSourceRange;
}

/** What a setting holds and shows, with its default. */
enum PluginSettingKind {
	/** A `String` field, shown as a text input. */
	TextSetting(defaultText:String);

	/** A `Bool` field, shown as a checkbox. */
	CheckboxSetting(defaultChecked:Bool);
}

/**
	One custom post type, registered with `register_post_type` on `init`,
	public and shown in the REST API and the block editor, with the
	`post` capabilities, unless it is hidden from visitors. Its post meta are the fields of its post type
	class, each registered with `register_post_meta` for this type only.
**/
typedef PluginPostType = {
	/** The post type class, such as `task.board.Task`, whose fields are the type's post meta. */
	final className:String;

	/**
		The post type key, which WordPress stores in every post of the type:
		the plugin's option prefix and the class name in snake case
		(`task_board_task`), or what the `name` option gives.
	**/
	final name:String;

	/** True when the `name` option gives `name`. */
	final namedType:Bool;

	/** The URL slug of the type's posts and archive: the class name in kebab case, such as `recipe-card`, or what the `urlSlug` option gives. */
	final slug:String;

	/** True when the `urlSlug` option gives `slug`. */
	final namedSlug:Bool;

	/** The name of one post of the type, such as `Task`, from which every label but `plural`'s is made. */
	final singular:String;

	/** The name of several posts, such as `Tasks`: the admin menu entry and the list's heading. */
	final plural:String;

	/**
		The editor features WordPress shows for the type, each once, in
		declared order, or none when empty; `custom-fields` is last when the
		declaration leaves it out and the type has meta, because WordPress
		leaves the meta out of the type's REST API otherwise.
	**/
	final supports:Array<PluginPostTypeSupport>;

	/** Whether a post may have a parent post, as pages do. */
	final hierarchical:Bool;

	/** Whether the type has an archive page at its slug. */
	final hasArchive:Bool;

	/**
		Whether the type has no pages and is not in the REST API, and only
		users who may edit the posts of others manage its posts. Such a type
		has no archive, and supports no comments and no trackbacks.
	**/
	final hiddenFromVisitors:Bool;

	/** The Dashicons icon of the admin menu entry without `dashicons-`, such as `list-view`; empty for WordPress's default icon. */
	final menuIcon:String;

	/** The type's post meta, in the order of the class's fields. */
	final meta:Array<PluginPostMeta>;

	final location:PluginSourceRange;
}

/** A feature of the post editor that a post type supports, as `register_post_type`'s `supports` names it. */
enum abstract PluginPostTypeSupport(String) to String {
	final SupportsTitle = "title";
	final SupportsEditor = "editor";
	final SupportsAuthor = "author";
	final SupportsThumbnail = "thumbnail";
	final SupportsExcerpt = "excerpt";
	final SupportsComments = "comments";
	final SupportsTrackbacks = "trackbacks";
	final SupportsRevisions = "revisions";
	final SupportsPageAttributes = "page-attributes";
	final SupportsPostFormats = "post-formats";
	final SupportsCustomFields = "custom-fields";

	/** Every value, in declaration order. */
	public static final ALL:Array<PluginPostTypeSupport> = [
		SupportsTitle,
		SupportsEditor,
		SupportsAuthor,
		SupportsThumbnail,
		SupportsExcerpt,
		SupportsComments,
		SupportsTrackbacks,
		SupportsRevisions,
		SupportsPageAttributes,
		SupportsPostFormats,
		SupportsCustomFields
	];
}

/**
	One post meta value of a post type, registered with
	`register_post_meta` for that type only: single, with its type, its
	default, its label, a generated sanitize callback, and a generated
	auth callback, and shown in the type's REST API with the schema of its
	type.
**/
typedef PluginPostMeta = {
	/** The field of the post type class that holds the value. */
	final field:String;

	/**
		The meta key: `_`, the plugin's option prefix and the field in snake
		case (`_task_board_due`), or what `@:key` gives.
	**/
	final key:String;

	/** True when `@:key` gives `key`. */
	final namedKey:Bool;

	final label:String;

	/** The value's type and its default, the value of a post that has none stored. */
	final kind:PluginMetaKind;

	/**
		The typed Haxe method that WordPress calls through `sanitize_meta`
		before it stores a value of the meta's type, `(value:T) -> T`, or
		null to store that value as it is.
	**/
	final sanitize:Null<PluginHookCallback>;

	/**
		A capability that a user needs, besides being allowed to edit the
		post, to add, change, or delete the value; null when being allowed to
		edit the post is enough.
	**/
	final capability:Null<String>;

	final location:PluginSourceRange;
}

/**
	One custom taxonomy, registered with `register_taxonomy` on `init`:
	public, in the REST API (which the block editor uses), with
	`show_admin_column`, and the capabilities of categories.
**/
typedef PluginTaxonomy = {
	/** The taxonomy class, such as `task.board.Topic`; it has no fields yet. */
	final className:String;

	/**
		The taxonomy key, which WordPress stores with every term: the
		plugin's option prefix and the class name in snake case
		(`task_board_topic`), or what the `name` option gives.
	**/
	final name:String;

	/** True when the `name` option gives `name`. */
	final namedTaxonomy:Bool;

	/** The URL slug of its term archives: the class name in kebab case, such as `topic`, or what the `urlSlug` option gives. */
	final slug:String;

	/** True when the `urlSlug` option gives `slug`. */
	final namedSlug:Bool;

	/** The name of one term, such as `Topic`, from which every label but `plural`'s is made. */
	final singular:String;

	/** The name of several terms, such as `Topics`. */
	final plural:String;

	/**
		The post types that the taxonomy is attached to, by their post type
		names, in declared order: post types of the plugin, `post`, or
		`page`.
	**/
	final postTypes:Array<String>;

	/** Whether a term may have a parent term, as categories do; otherwise terms are flat, as tags are. */
	final hierarchical:Bool;

	final location:PluginSourceRange;
}

/** The type of a post meta value, with its default. */
enum PluginMetaKind {
	/** A `String`, the meta type `string`. */
	StringMeta(defaultText:String);

	/** A `Bool`, the meta type `boolean`. */
	BoolMeta(defaultValue:Bool);

	/** An `Int`, the meta type `integer`, from -2147483648 to 2147483647. */
	IntMeta(defaultValue:Int);

	/** An enum abstract over `String`, the meta type `string` with the words of its constants, one of which is the default, as the schema's `enum`. */
	ChoiceMeta(defaultWord:String, words:Array<String>);
}

/**
	One Gutenberg block of the plugin. WordPress registers it from
	`blocks/<the name after the slash>/block.json`, which the editor compile
	writes from the attributes class.
**/
typedef PluginBlock = {
	/** The block name, such as `recipe-cards/recipe`. */
	final name:String;

	/** The attributes class, such as `recipe.cards.Recipe`. */
	final attributes:String;

	/**
		A dynamic block's attributes in declaration order, each the field of
		the attributes record that render receives; empty for a static block,
		whose attributes only the editor reads. wphx refuses a build whose
		`block.json` attributes differ from these.
	**/
	final fields:Array<PluginHookParameter>;

	/** The server function of a dynamic block; null for a static block, whose front end is the HTML it saved. */
	final render:Null<PluginRenderCall>;

	/**
		The block context that a dynamic block's render function receives,
		such as `postId` from the post being shown; null when the block
		declares none. Its field names are the context names that `block.json`
		lists in `usesContext`.
	**/
	final context:Null<PluginBlockContext>;

	/**
		The block's front-end stylesheet: a `.css` file in one of the
		project's asset roots, by its path from the project root, such as
		`assets/card.css`, which wphx publishes as `blocks/<name>/style.css`
		and `block.json` names as `style`; null when the block has none.
	**/
	final style:Null<String>;

	/**
		The function that the plugin's view script runs on the front end for
		this block, as a Haxe path such as `typed.cards.editor.CardFront.start`;
		null when the block has none. Every block with one names the plugin's
		one view script as `viewScript` in `block.json`.
	**/
	final viewScript:Null<String>;

	final location:PluginSourceRange;
}

/**
	The context record of a dynamic block: the class that its render
	function takes, and its fields in declaration order.
**/
typedef PluginBlockContext = {
	/** The context class, such as `typed.cards.CardContext`. */
	final className:String;

	final fields:Array<PluginContextField>;
}

/**
	One field of a block's context record: the name of the context value
	WordPress gives the block, and its type with the default the render
	function receives when WordPress gives none.
**/
typedef PluginContextField = {
	final name:String;
	final value:PluginContextValue;
}

/** The type of a context value, with its default. */
enum PluginContextValue {
	ContextString(defaultValue:String);
	ContextInt(defaultValue:Int);
	ContextBool(defaultValue:Bool);
}

/** What one `editor` entry of `WordPress.plugin` adds to the block editor. */
enum abstract PluginEditorKind(String) to String {
	/** A sidebar with its entry in the editor's Options menu (`Editor.sidebar`). */
	final Sidebar = "sidebar";

	/** A typed `@wordpress/data` store (`Editor.store`). */
	final Store = "store";

	/** A function the editor script calls when it loads (`Editor.onLoad`). */
	final OnLoad = "onLoad";

	/** A Document settings panel that edits a post type's meta (`Editor.metaPanel`). */
	final MetaPanel = "metaPanel";
}

/**
	One `editor` entry of `WordPress.plugin`. The editor script registers the
	entries after the blocks, in declared order.
**/
typedef PluginEditorExtension = {
	final kind:PluginEditorKind;

	/**
		A sidebar's name in WordPress's editor plugin registry, such as
		`todo-readiness-runway`, which is also its sidebar's name; WordPress
		stores the open and pinned sidebar under it. For a store, the static
		field that holds it, and for an onLoad entry, the function, as a Haxe
		path such as `todo.lab.editor.TodoStore.store`. For a meta panel, the
		name of the post type whose meta it edits, such as `task_board_task`,
		one of `postTypes`.
	**/
	final name:String;

	final location:PluginSourceRange;
}

/**
	The markup-package function that renders a dynamic block: it takes the
	block's attributes as one record of the attributes class, then the
	block's context record when the block declares one, then the block's
	inner content when it takes it, then the result of `loader` when the
	block has one, then the settings objects, and returns ServerMarkup.
**/
typedef PluginRenderCall = {
	final className:String;
	final methodName:String;

	/** The name of the parameter that receives the attributes record. */
	final attributesName:String;

	/** The name of the parameter that receives the context record; null when the block declares no context. */
	final contextName:Null<String>;

	/** The name of the `BlockContent` parameter that receives the block's inner content; null when the function does not take it. */
	final contentName:Null<String>;

	final settings:Array<PluginSettingsParameter>;

	/** The private-runtime function whose result render takes after the attributes record, or null. */
	final loader:Null<PluginLoader>;

	final location:PluginSourceRange;
}

/**
	A public static function of the private runtime, which stock Haxe
	compiles and which may read WordPress through `wordpresshx.api`, whose
	result a markup function takes: a dynamic block's render function or a
	settings page intro. The generated adapter calls it first, then rebuilds
	its result from the private runtime's values and checks it, as the REST
	adapter checks an answer, and passes it on only when every value has its
	declared type.
**/
typedef PluginLoader = {
	final className:String;
	final methodName:String;

	/**
		The name of its parameter that takes the block's attributes record
		first, or an admin action's form object; null when it takes none, and
		always null for the loader of an intro or an admin page.
	**/
	final attributesName:Null<String>;

	/** A block loader can take the declared context after its attributes. Other loaders leave this null. */
	final contextName:Null<String>;

	/** The settings objects it takes after any attributes and context, in order. */
	final settings:Array<PluginSettingsParameter>;

	/**
		What it returns, which `PluginPlanRules.markupValue` admits: a
		record of String, Int, Bool, and enum fields, an Array of such
		records, or an Array<String>.
	**/
	final result:PluginResponse;

	/** The name of the markup function's parameter that receives the result. */
	final parameter:String;

	final location:PluginSourceRange;
}

/**
	One admin notice. On the `admin_notices` action, which WordPress fires
	on the screens of a site's admin, the notice is shown to a user who has
	`capability` on a screen of `screens`, when its message function returns
	a message that is not empty. WordPress prints it with
	`wp_admin_notice()`, which writes core's notice markup around the
	message and passes the whole notice through `wp_kses_post`.
**/
typedef PluginAdminNotice = {
	/**
		The function that returns the message, after the settings objects it
		takes: a function of the private runtime that returns text
		(`HookString`), which the notice escapes with `esc_html`, or a
		function of the markup package that returns inline server HXX
		(`HookMarkup`), which is escaped already. It takes no WordPress
		values (`parameters` is empty). An empty message shows no notice.
	**/
	final message:PluginHookCallback;

	/** The notice's color and icon: `wp_admin_notice()`'s `type`. */
	final type:PluginNoticeType;

	/**
		Whether the notice has core's dismiss button. Core's script removes the
		notice from the page when it is pressed, and nothing remembers it: the
		notice shows again on the next screen that shows it.
	**/
	final dismissible:Bool;

	/** The capability that a user needs to see the notice, checked with `current_user_can()`; null for every user who sees the screen. */
	final capability:Null<String>;

	/**
		The IDs of the admin screens that show the notice (`WP_Screen::$id`),
		each once, in declared order: `dashboard`, `plugins`, or
		`settings_page_<slug>` for a settings page of the plugin; empty for
		every screen that fires `admin_notices`.
	**/
	final screens:Array<String>;

	final location:PluginSourceRange;
}

/**
	One admin page below the Tools menu, whose body is server HXX. WordPress
	registers it with `add_management_page()` and refuses it to a user
	without `capability`; the page method checks the capability again,
	prints the heading, the result of the action that the user just ran, and
	the body.
**/
typedef PluginAdminPage = {
	/** The menu slug: the plugin slug and the words of the body's class name (`PluginPlanRules.classSlug`). */
	final slug:String;

	/** The heading, the browser title and the menu entry. */
	final title:String;

	/** The capability that opens the page and that every action of it needs, checked with `current_user_can()`. */
	final capability:String;

	/** The markup-package function of the page's body: it takes what `loader` returns, then its settings objects (`parameters` is empty). */
	final body:PluginHookCallback;

	/** The function that reads what the body shows, or null when the body takes only settings. */
	final loader:Null<PluginLoader>;

	final actions:Array<PluginAdminAction>;
	final location:PluginSourceRange;
}

/**
	What one form of an admin page runs. WordPress fires
	`admin_post_<name>` for a logged-in user who sends the form to
	`admin-post.php`; the generated method checks the form's nonce, the
	capabilities, every submitted field and each post that a field names
	before it calls `handler`, keeps the answer for the user's next view of the page, and redirects
	there.
**/
typedef PluginAdminAction = {
	/** The action and nonce name: the plugin slug and the words of the form class's name (`PluginPlanRules.classSlug`). */
	final name:String;

	/** The form class, whose fields the form sends. */
	final form:String;

	/** The capability that the action needs besides the page's, or null. */
	final capability:Null<String>;

	/** The fields of the form class in declaration order. */
	final fields:Array<PluginFormField>;

	/**
		The private-runtime function that the form runs: `attributesName` is
		its parameter for the form object, and `result` the type and message
		of the notice that the page then shows (`PluginPlanRules.ACTION_RESULT`).
	**/
	final handler:PluginLoader;
}

/** One field of a form class. */
typedef PluginFormField = {
	final name:String;
	final type:PluginFormType;
}

/** What a form field holds, and so what the generated PHP checks before the action runs. */
enum PluginFormType {
	/** A value as the form sends it: `HookString`, `HookInt` or `HookBool`. */
	FormValue(type:PluginHookValue);

	/**
		A `PostOf` the plugin's post type class `className`. The form sends
		the post's ID; the generated PHP reads the post, which must be one of
		that type that the user may edit.
	**/
	FormPost(className:String);
}

/** The type of an admin notice, as `wp_admin_notice()` names it; core gives each its own color. */
enum abstract PluginNoticeType(String) to String {
	final NoticeSuccess = "success";
	final NoticeInfo = "info";
	final NoticeWarning = "warning";
	final NoticeError = "error";

	/** Every type, in declaration order. */
	public static final ALL:Array<PluginNoticeType> = [NoticeSuccess, NoticeInfo, NoticeWarning, NoticeError];
}
