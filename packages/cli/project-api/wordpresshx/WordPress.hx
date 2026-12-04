package wordpresshx;

#if macro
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
		Each entry is one `Rest.get` call.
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
		`SettingsPage.options` call. WordPress registers, renders, and saves
		them through its Settings API.
	**/
	@:optional final settingsPages:Array<SettingsPageRegistration>;
}

enum abstract WordPressTarget(String) {
	final Plugin = "plugin";
}

typedef PluginDefinition = {
	final target:WordPressTarget;
}

/**
	A WordPress action. `Callback` is the native argument list that WordPress
	passes to listeners, written as a Haxe function type. `Hooks` holds the
	reviewed actions, `CoreHooks` the WordPress 7.0 actions generated from core
	docblocks; `Hook.declareAction` declares any other.
**/
abstract ActionHook<Callback>(String) {
	@:allow(wordpresshx.Hooks) @:allow(wordpresshx.CoreHooks) function new(name:String) {
		this = name;
	}
}

/**
	A WordPress filter. The first parameter of `Callback` is the filtered value,
	the remaining parameters are the extra native arguments, and the return
	type is the filtered value type. `Hooks` holds the reviewed filters,
	`CoreHooks` the generated WordPress 7.0 filters; `Hook.declareFilter`
	declares any other.
**/
abstract FilterHook<Callback>(String) {
	@:allow(wordpresshx.Hooks) @:allow(wordpresshx.CoreHooks) function new(name:String) {
		this = name;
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
		`WP_REST_Server`. `Rest.get` routes are registered on this action.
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
	public static macro function action(hook:Expr, callback:Expr, ?priority:Expr):ExprOf<HookRegistration> {
		return WordPress.collectHook(false, hook, callback, priority);
	}

	public static macro function filter(hook:Expr, callback:Expr, ?priority:Expr):ExprOf<HookRegistration> {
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

		Each argument is a named `String`, `Int`, or `Bool`. A callback may take
		fewer arguments than the hook passes, so a contract may stop before an
		argument of another type. The name uses lowercase letters, digits, and
		underscores. A hook that `Hooks` reviews cannot be declared, nor `all`,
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
		its first argument. WooCommerce passes the price HTML and then the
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
		check does not pass.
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

/** Compile-time marker for one collected REST route. */
final class RestRoute {
	/** The value every `Rest.get` call expands to; never emitted. */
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

		The handler returns a record of `String`, `Int`, and `Bool` fields,
		which WordPress sends as a JSON object with status 200. A handler that
		returns `Null<Record>` may return null; the route then answers 404
		with the error code `wordpresshx_not_found`.
	**/
	public static macro function get(path:ExprOf<String>, ?permission:ExprOf<Permission>, ?handler:Expr):ExprOf<RestRoute> {
		return WordPress.collectRoute("GET", path, permission, handler);
	}
}

/**
	The WordPress capability that a settings page requires. WordPress checks it
	before it shows the page.

	`options.php`, which saves every settings page, checks `manage_options`
	unless the `option_page_capability_<group>` filter changes it. Only
	`Capability.ManageOptions` is admitted, so the two checks agree; another
	capability needs that filter, generated beside its page. It is the
	`Capability` type that REST routes use, under the name settings pages
	had before routes shared it.
**/
typedef SettingsCapability = Capability;

/**
	The required fields of one `SettingsPage.options` call. The macro also
	admits an optional `intro`, documented on `SettingsPage.options`.
**/
typedef SettingsPageOptions = {
	/**
		The page slug in `options-general.php?page=<slug>`, which is also the
		settings group: the plugin slug, or the plugin slug followed by
		`-` and more lowercase words joined by hyphens. It may not be one of
		WordPress's own settings groups, such as `general` or `media`.
	**/
	final slug:String;

	/** The page heading and the browser title. */
	final title:String;

	/** The entry under the Settings menu. */
	final menuTitle:String;

	/** The capability a user needs to open the page and to save it. */
	final capability:SettingsCapability;

	/** The settings on the page, each one `Setting.field` call, in display order. */
	final settings:Array<SettingRegistration>;
}

/** Compile-time marker for one collected settings page. */
final class SettingsPageRegistration {
	/** The value every `SettingsPage.options` call expands to; never emitted. */
	@:noCompletion public static final collected:SettingsPageRegistration = null;

	function new() {}
}

/** Compile-time marker for one collected setting. */
final class SettingRegistration {
	/** The value every `Setting.field` call expands to; never emitted. */
	@:noCompletion public static final collected:SettingRegistration = null;

	function new() {}
}

/**
	An admin page under the WordPress Settings menu. List it in
	`WordPress.plugin({settingsPages: [...]})`.

	The generated plugin registers the page with `add_options_page` on
	`admin_menu`, its settings with `register_setting` on `init` (so the
	sanitize method and the default apply in every request, as for core's
	own settings), and its section and fields with `add_settings_section` and
	`add_settings_field` on `admin_init`. The page is the standard Settings
	API form: `settings_fields` writes the settings group and its nonce, and
	WordPress `options.php` checks the capability and the nonce before it
	saves.
**/
final class SettingsPage {
	/**
		Declare one settings page with the fields of `SettingsPageOptions`
		and, optionally, `intro`.

		`intro` names server HXX that the page prints between its heading and
		its form: a public static function of the markup package,
		`<entry package>.markup`, that returns `ServerMarkup`. It takes the
		current value of each setting, in the order `settings` lists them,
		each parameter named after its option and typed like the setting
		(`String` for a text field, `Bool` for a checkbox):

		```haxe
		SettingsPage.options({
			slug: "greeting-settings",
			title: "Greeting settings",
			menuTitle: "Greeting",
			capability: SettingsCapability.ManageOptions,
			settings: [Setting.field("greeting_settings_text", "Greeting text", Greeting.cleanText)],
			intro: GreetingPage.intro // intro(greeting_settings_text:String):ServerMarkup
		})
		```

		The intro does not replace or change the form, which stays the native
		Settings API form. Its type depends on the page's settings, so the
		macro checks it rather than this typedef.
	**/
	public static macro function options(page:ExprOf<SettingsPageOptions>):ExprOf<SettingsPageRegistration> {
		return WordPress.collectSettingsPage(page);
	}
}

/**
	One WordPress option stored through the Settings API and shown as a field
	on its settings page.

	`name` is the option name for `get_option`; it starts with the plugin slug
	written with underscores, followed by `_`. `label` is the field label.
	`sanitize` is a named public static method that receives the submitted
	value and returns the value to store. Its type is the setting's type:

	- `(value:String) -> String`: a text field;
	- `(value:Bool) -> Bool`: a checkbox.

	WordPress can call the sanitize method more than once for one save: the
	first save of an option goes through `update_option` and then
	`add_option`, which both sanitize. Applying it to its own result must
	give the same value.

	To read a setting, give a hook callback, a route handler, or a dynamic
	block's render function a parameter named after it, typed like the
	setting, after the values WordPress passes to the function: the leading
	hook arguments the callback takes (an action may take only settings), the
	route's path values, or the block's attributes:

	```haxe
	public static function shoutTitle(title:String, greeting_settings_shout:Bool):String
	```

	A parameter whose name starts with the option prefix always receives a
	setting, so an unknown name or another type is a compile error. The
	generated adapter passes the stored value as the field shows it: a text
	that is not a string is `""`, and a checkbox is true only for `true` or
	`"1"`.
**/
final class Setting {
	public static macro function field(name:ExprOf<String>, label:ExprOf<String>, sanitize:Expr):ExprOf<SettingRegistration> {
		return WordPress.collectSetting(name, label, sanitize);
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
}

/** A markup-package function that generated PHP calls. */
private typedef PlannedMarkupFunction = {
	final caller:MarkupCaller;
	final className:String;
	final methodName:String;
	final parameters:Array<PluginHookParameter>;

	/** The planned result of a hook or sanitize callback in `wordpress-hx-private-callbacks`; null elsewhere. */
	final result:Null<PluginHookValue>;
}

private typedef HookContract = {
	final name:String;
	final isFilter:Bool;
	final arguments:Array<{name:String, t:Type}>;
	final result:Type;

	/** `<class>.<field>` of a contract the project declared; null for a reviewed contract of `Hooks`. */
	final declaration:Null<String>;
}

/** A hook reference: a static field of type `ActionHook` or `FilterHook`, initialized with a literal hook name. */
private typedef HookReference = {
	final name:String;
	final isFilter:Bool;
	final callbackType:Type;
}

/** A declared contract in the plan, and the `<class>.<field>` that declares it. */
private typedef DeclaredContract = {
	final contract:PluginHookContract;
	final declaration:String;
}

/** A resolved public static project method, before hook- or route-specific checks. */
private typedef StaticMethod = {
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
}

/** A collected route as its template shows it, for the duplicate and unreachable-route checks. */
private typedef RouteShape = {
	/** The method, namespace, and template, such as `GET recipe-cards/v1/posts/{id}`. */
	final display:String;

	/** The path's segments between slashes, or null when a value has a pattern of its own, which the macro does not compare. */
	final segments:Null<Array<RouteSegment>>;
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
#end

/** Haxe-first WordPress declarations collected at compile time. */
final class WordPress {
	#if macro
	static var collected:Null<PluginPlan>;
	static var writerRegistered = false;

	/** Non-null only while `WordPress.plugin` types its `hooks` entries; each position is the callback reference. */
	static var hookCollection:Null<Array<Collected<PluginHook>>>;

	/** The declared contracts of the registered hooks, one per hook name, in first-registration order. */
	static var declaredContracts:Array<DeclaredContract> = [];

	/** Non-null only while `WordPress.plugin` types its `routes` entries; each position is the handler reference. */
	static var routeCollection:Null<Array<Collected<PluginRoute>>>;

	/** The REST namespace of every route of the plugin, read before its routes. */
	static var restNamespace = "";

	/** The shapes of the routes collected so far, in registration order. */
	static var routeShapes:Array<RouteShape> = [];

	/** Non-null only while `WordPress.plugin` types its `settingsPages` entries. */
	static var settingsPageCollection:Null<Array<PluginSettingsPage>>;

	/** Non-null only while `SettingsPage.options` types its `settings` entries; each position is the option name. */
	static var settingCollection:Null<Array<Collected<PluginSetting>>>;

	/**
		Every setting of the plugin, collected before its hooks and routes so
		that their callbacks can take settings as parameters.
	**/
	static var declaredSettings:Array<PluginSetting> = [];
	#end

	/**
		Declare the project as an ordinary WordPress plugin. The zero-argument
		form derives every conventional value from the scaffold identity.
	**/
	public static macro function plugin(?options:ExprOf<PluginOptions>):ExprOf<PluginDefinition> {
		final position = Context.currentPos();
		if (collected != null) {
			Context.error("A project may declare exactly one WordPress plugin", position);
		}
		final slug = requiredDefine("wordpress-hx-project-id", position);
		final profile = requiredDefine("wordpress-hx-profile", position);
		if (profile != "wp70-release") {
			Context.error("WordPress.plugin requires the exact wp70-release profile", position);
		}
		if (!PluginPlanRules.validSlug(slug)) {
			Context.error("WordPress.plugin requires a lowercase portable project slug", position);
		}

		final displayName = display(slug);
		final values = [
			"name" => displayName,
			"description" => displayName + " generated by WordPressHx.",
			"version" => "0.0.0",
			"author" => "WordPressHx project",
			"license" => "GPL-2.0-or-later",
			"updateUri" => PluginPlanRules.NO_UPDATE_URI,
			"namespace" => PhpTargetRules.defaultNamespace(slug)
		];
		declaredSettings = [];
		declaredContracts = [];
		restNamespace = RestRules.defaultNamespace(slug);
		routeShapes = [];
		final declared:CollectedOptions = options == null ? {hooks: [], routes: [], settingsPages: []} : readOptions(options, values);
		validate(values, position);
		checkAdapterNames(declared);
		final blockRenders = collectBlockRenders(position);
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
			blockRenders: blockRenders
		};
		registerWriter(position);
		return macro({target: wordpresshx.WordPress.WordPressTarget.Plugin} : wordpresshx.WordPress.PluginDefinition);
	}

	#if macro
	static function readOptions(options:ExprOf<PluginOptions>, values:Map<String, String>):CollectedOptions {
		return switch options.expr {
			case EObjectDecl(fields):
				var hooks:Null<Array<Collected<PluginHook>>> = null;
				var routes:Null<Array<Collected<PluginRoute>>> = null;
				var settingsPages:Null<Array<PluginSettingsPage>> = null;
				var namespaceExpr:Null<Expr> = null;
				// Settings first, wherever they are written: a hook callback or route
				// handler may take a setting as a parameter. The REST namespace before
				// the routes, which carry it.
				for (field in fields) {
					if (field.field == "restNamespace") {
						if (namespaceExpr != null) {
							Context.error("WordPress.plugin restNamespace may be declared once", field.expr.pos);
						}
						namespaceExpr = field.expr;
						restNamespace = checkedRestNamespace(field.expr);
					}
					if (field.field == "settingsPages") {
						if (settingsPages != null) {
							Context.error("WordPress.plugin settingsPages may be declared once", field.expr.pos);
						}
						settingsPages = collectSettingsPages(field.expr);
						declaredSettings = [for (page in settingsPages) for (setting in page.settings) setting];
					}
				}
				for (field in fields) {
					if (field.field == "settingsPages" || field.field == "restNamespace") {
						continue;
					}
					if (field.field == "hooks") {
						if (hooks != null) {
							Context.error("WordPress.plugin hooks may be declared once", field.expr.pos);
						}
						hooks = collectHooks(field.expr);
						continue;
					}
					if (field.field == "routes") {
						if (routes != null) {
							Context.error("WordPress.plugin routes may be declared once", field.expr.pos);
						}
						if (namespaceExpr == null && RestRules.coreNamespace(restNamespace)) {
							Context.error("WordPress.plugin routes would be in the REST namespace `"
								+ restNamespace
								+
								"`, the plugin slug followed by /v1, but WordPress 7.0 registers its own routes there; set restNamespace to one unique to the plugin, such as \""
								+ restNamespace.split("/")[0]
								+ "-plugin/v1\"",
								field.expr.pos);
						}
						routes = collectRoutes(field.expr);
						continue;
					}
					if (!values.exists(field.field)) {
						Context.error("Unknown WordPress.plugin option " + field.field, field.expr.pos);
					}
					final value = switch field.expr.expr {
						case EConst(CString(source, _)): source;
						case _: Context.error("WordPress.plugin options must be literal strings", field.expr.pos);
					};
					if (field.field == "updateUri" && !PluginPlanRules.validUpdateUri(value)) {
						Context.error("WordPress.plugin updateUri must be an https URI with a host, such as https://updates.example.com/my-plugin/. "
							+ "Leave it out to emit `Update URI: false`, which stops WordPress.org from offering a plugin with the same slug as an update",
							field.expr.pos);
					}
					values.set(field.field, value);
				}
				if (namespaceExpr != null && (routes == null || routes.length == 0)) {
					Context.error("WordPress.plugin restNamespace is the namespace of the plugin's routes, but it declares none; remove it or add routes",
						namespaceExpr.pos);
				}
				{
					hooks: hooks == null ? [] : hooks,
					routes: routes == null ? [] : routes,
					settingsPages: settingsPages == null ? [] : settingsPages
				};
			case EConst(CIdent("null")):
				{hooks: [], routes: [], settingsPages: []};
			case _:
				Context.error("WordPress.plugin options must be an inline typed object", options.pos);
		};
	}

	/**
		Hook callbacks, route handlers, and permission checks become methods of
		one PHP adapter class, and PHP method names are case-insensitive. Hook
		callbacks are checked against each other when collected; this checks
		routes against hooks and each other, whichever option comes first.
	**/
	static function checkAdapterNames(options:CollectedOptions):Void {
		final owners = new Map<String, String>();
		final positions = new Map<String, Position>();
		for (hook in options.hooks) {
			owners.set(PhpTargetRules.adapterMethodKey(hook.value.callback.methodName), qualified(hook.value.callback));
			positions.set(PhpTargetRules.adapterMethodKey(hook.value.callback.methodName), hook.position);
		}
		for (collectedRoute in options.routes) {
			final route = collectedRoute.value;
			final handler = qualified(route.handler);
			final handlerName = PhpTargetRules.adapterMethodKey(route.handler.methodName);
			final handlerOwner = owners.get(handlerName);
			if (handlerOwner != null && handlerOwner != handler) {
				Context.error(handlerOwner
					+ " and REST handler "
					+ handler
					+ " would share one PHP adapter method name; PHP method names are case-insensitive, so rename one of them",
					collectedRoute.position);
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
						Context.error(owner
							+ " would share the PHP adapter method name "
							+ method
							+ " with the generated permission check for the capability "
							+ capability
							+ "; rename "
							+ owner,
							route.position);
					}
					owners.set(method, method);
			}
		}
		if (options.settingsPages.length > 0) {
			var generated = PhpTargetRules.settingsRegistrationMethods();
			for (page in options.settingsPages) {
				generated = generated.concat(PhpTargetRules.settingsPageMethods(page.slug, [for (setting in page.settings) setting.name]));
			}
			for (method in generated) {
				final owner = owners.get(method);
				final position = positions.get(method);
				if (owner != null && position != null) {
					Context.error(owner
						+ " has the name of the PHP adapter method "
						+ method
						+ " that WordPressHx generates for a settings page; PHP method names are case-insensitive, so rename it",
						position);
				}
			}
		}
		if (options.routes.length > 0) {
			final contract = restApiInitContract();
			if (contract == null || contract.isFilter || contract.name != "rest_api_init") {
				Context.error("WordPress REST routes need the reviewed rest_api_init action contract in wordpresshx.WordPress.Hooks",
					options.routes[0].position);
			}
		}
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

	/** Type each listed settings page in source order; that order is the Settings menu order. */
	static function collectSettingsPages(expression:Expr):Array<PluginSettingsPage> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: Context.error("WordPress.plugin settingsPages must be an inline array of SettingsPage.options calls", expression.pos);
		};
		final pages:Array<PluginSettingsPage> = [];
		final message = "Each WordPress.plugin settingsPages entry must be exactly one SettingsPage.options call";
		for (entry in entries) {
			if (!isCall(entry, "options")) {
				Context.error(message, entry.pos);
			}
			final before = pages.length;
			settingsPageCollection = pages;
			final typed = Context.typeExpr(entry);
			settingsPageCollection = null;
			if (pages.length != before + 1 || !isMarker(typed, "SettingsPageRegistration")) {
				Context.error(message, entry.pos);
			}
		}
		return pages;
	}

	public static function collectSettingsPage(page:Expr):Expr {
		final position = Context.currentPos();
		final pages = settingsPageCollection;
		if (pages == null) {
			Context.error("SettingsPage.options must be listed in WordPress.plugin({settingsPages: [...]})", position);
		}
		final fields = switch page.expr {
			case EObjectDecl(values): values;
			case _: Context.error("SettingsPage.options takes an inline object with slug, title, menuTitle, capability, settings, and an optional intro",
					page.pos);
		};
		final known = ["slug", "title", "menuTitle", "capability", "settings"];
		final seen = new Map<String, Expr>();
		for (field in fields) {
			if (known.indexOf(field.field) < 0 && field.field != "intro") {
				Context.error("Unknown SettingsPage.options field " + field.field, field.expr.pos);
			}
			if (seen.exists(field.field)) {
				Context.error("SettingsPage.options field " + field.field + " may be declared once", field.expr.pos);
			}
			seen.set(field.field, field.expr);
		}
		final capabilityExpr = seen.get("capability");
		if (capabilityExpr == null) {
			Context.error("SettingsPage.options requires capability: the WordPress capability a user needs to open the page and save it, such as SettingsCapability.ManageOptions",
				page.pos);
		}
		for (name in known) {
			if (!seen.exists(name)) {
				Context.error("SettingsPage.options requires " + name, page.pos);
			}
		}
		final slug = literalText(requiredField(seen, "slug"), "SettingsPage.options slug");
		final pluginSlug = requiredDefine("wordpress-hx-project-id", position);
		if (!PluginPlanRules.ownedSlug(slug, pluginSlug)) {
			Context.error("SettingsPage.options slug `"
				+ shown(slug)
				+ "` must be the plugin slug `"
				+ pluginSlug
				+ "` or start with `"
				+ pluginSlug
				+ "-`, in lowercase words joined by hyphens: WordPress asks plugins to prefix the names they own",
				requiredField(seen, "slug").pos);
		}
		if (PluginPlanRules.coreSettingsGroups().indexOf(slug) >= 0) {
			Context.error("SettingsPage.options slug `"
				+ slug
				+ "` is a WordPress settings group; saving this page would also save every core option in that group, so use a longer slug such as `"
				+ slug
				+ "-settings`",
				requiredField(seen, "slug").pos);
		}
		final title = displayText(requiredField(seen, "title"), "SettingsPage.options title");
		final menuTitle = displayText(requiredField(seen, "menuTitle"), "SettingsPage.options menuTitle");
		final capability = capabilityConstant(capabilityExpr);
		final collectedSettings = collectSettings(requiredField(seen, "settings"));
		final settings = [for (setting in collectedSettings) setting.value];
		final introExpr = seen.get("intro");
		final intro = introExpr == null ? null : settingsIntro(introExpr, settings);
		for (existing in pages) {
			if (existing.slug == slug) {
				Context.error("Duplicate settings page slug `" + slug + "`: WordPress keeps one admin page and one settings group per slug",
					requiredField(seen, "slug").pos);
			}
			for (setting in collectedSettings) {
				for (other in existing.settings) {
					if (other.name == setting.value.name) {
						Context.error("Duplicate setting `" + setting.value.name + "`: WordPress stores one option per name", setting.position);
					}
				}
			}
		}
		pages.push({
			slug: slug,
			title: title,
			menuTitle: menuTitle,
			capability: capability,
			settings: settings,
			intro: intro,
			location: sourceLocation(position)
		});
		return macro wordpresshx.WordPress.SettingsPageRegistration.collected;
	}

	/**
		The intro of a settings page. The page method passes it the value of
		each setting, named after its option, in the order the page lists them,
		and prints its result between the heading and the form without
		escaping it again. So it must be server HXX: a function of the markup
		package that returns exactly `ServerMarkup` and takes exactly those
		parameters. This stock compile sees only its signature; the reflaxe.php
		compile of the package checks it again (checkMarkupCallbacks).
	**/
	static function settingsIntro(expression:Expr, settings:Array<PluginSetting>):PluginHookCallback {
		final label = "SettingsPage.options intro";
		final method = staticMethod(expression, label);
		if (!inMarkupPackage(method.className)) {
			final pack = markupPackage();
			Context.error(label
				+ " "
				+ method.display
				+ " must be in the markup package"
				+ (pack == null ? ", and this build has none" : " " + pack)
				+ ": only that package compiles server HXX, which escapes every value the page prints",
				expression.pos);
		}
		final expected = "(" + [for (setting in settings) setting.name + ":" + setting.type].join(", ") + "):ServerMarkup";
		if (!exactly(method.result, isServerMarkup)) {
			Context.error(label
				+ " "
				+ method.display
				+ " returns "
				+ TypeTools.toString(method.result)
				+ ", but the page prints the intro as HTML without escaping it again, so it must return ServerMarkup: "
				+ method.display
				+ expected,
				expression.pos);
		}
		var same = method.arguments.length == settings.length;
		for (index in 0...method.arguments.length) {
			final argument = method.arguments[index];
			same = same
				&& !argument.opt
				&& argument.name == settings[index].name
				&& exactly(argument.t, type -> markupParameterType(type) == settings[index].type);
		}
		if (!same) {
			final actual = "(" + [
				for (argument in method.arguments)
					(argument.opt ? "?" : "") + argument.name + ":" + TypeTools.toString(argument.t)
			].join(", ") + ")";
			Context.error(label
				+ " "
				+ method.display
				+ " takes "
				+ actual
				+ ", but the page passes the value of each setting, named after its option, in the order the settings are listed: "
				+ method.display
				+ expected,
				expression.pos);
		}
		return {
			className: method.className,
			methodName: method.methodName,
			parameters: [for (setting in settings) {name: setting.name, type: setting.type}],
			returnType: HookMarkup,
			location: method.location
		};
	}

	static function collectSettings(expression:Expr):Array<Collected<PluginSetting>> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: Context.error("SettingsPage.options settings must be an inline array of Setting.field calls", expression.pos);
		};
		if (entries.length == 0) {
			Context.error("SettingsPage.options settings must list at least one Setting.field", expression.pos);
		}
		final settings:Array<Collected<PluginSetting>> = [];
		final message = "Each SettingsPage.options settings entry must be exactly one Setting.field call";
		for (entry in entries) {
			if (!isCall(entry, "field")) {
				Context.error(message, entry.pos);
			}
			final before = settings.length;
			settingCollection = settings;
			final typed = Context.typeExpr(entry);
			settingCollection = null;
			if (settings.length != before + 1 || !isMarker(typed, "SettingRegistration")) {
				Context.error(message, entry.pos);
			}
		}
		return settings;
	}

	public static function collectSetting(name:Expr, label:Expr, sanitize:Expr):Expr {
		final position = Context.currentPos();
		final settings = settingCollection;
		if (settings == null) {
			Context.error("Setting.field must be listed in SettingsPage.options({settings: [...]})", position);
		}
		final optionName = literalText(name, "Setting.field name");
		final prefix = optionPrefix(position);
		if (!PluginPlanRules.validOptionName(optionName, prefix)) {
			Context.error("Setting.field name `"
				+ shown(optionName)
				+ "` must start with `"
				+ prefix
				+
				"` (the plugin slug), use lowercase letters, digits, and underscores, and have at most 191 characters: WordPress asks plugins to prefix the options they own",
				name.pos);
		}
		final fieldLabel = displayText(label, "Setting.field label");
		final callback = settingCallback(sanitize, optionName);
		for (existing in settings) {
			if (existing.value.name == optionName) {
				Context.error("Duplicate setting `" + optionName + "`: WordPress stores one option per name", name.pos);
			}
		}
		settings.push({
			value: {
				name: optionName,
				label: fieldLabel,
				type: callback.returnType,
				sanitize: callback,
				location: sourceLocation(position)
			},
			position: name.pos
		});
		return macro wordpresshx.WordPress.SettingRegistration.collected;
	}

	/** A sanitize callback has the shape `(value:T) -> T`; T is the setting's type. */
	static function settingCallback(expression:Expr, optionName:String):PluginHookCallback {
		final label = "Setting.field sanitize";
		final method = staticMethod(expression, label + " callback");
		if (inMarkupPackage(method.className)) {
			Context.error(label
				+ " callback "
				+ method.display
				+ " is in the markup package "
				+ markupPackage()
				+ ", which reflaxe.php compiles for server HXX; a sanitize callback returns the value to store, so declare it outside "
				+ markupPackage(),
				expression.pos);
		}
		final prefix = optionPrefix(expression.pos);
		for (index in 1...method.arguments.length) {
			if (StringTools.startsWith(method.arguments[index].name, prefix)) {
				Context.error(label
					+ " callback "
					+ method.display
					+ " parameter "
					+ method.arguments[index].name +
						" asks for a setting, but WordPress passes a sanitize callback only the submitted value; read settings in a hook callback, a route handler, or a dynamic block's render function",
					expression.pos);
			}
		}
		if (method.arguments.length != 1) {
			Context.error(label
				+ " callback "
				+ method.display
				+ " must accept exactly one parameter, the submitted value, and return the value to store",
				expression.pos);
		}
		final argument = method.arguments[0];
		if (argument.opt) {
			Context.error(label + " callback " + method.display + " parameter " + argument.name + " must be required", expression.pos);
		}
		if (PhpTargetRules.isSuperglobal(argument.name)) {
			Context.error(label
				+ " callback "
				+ method.display
				+ " parameter "
				+ argument.name
				+ " has the name of a PHP superglobal, which PHP does not allow as a parameter; rename it",
				expression.pos);
		}
		final type = settingType(argument.t, "Setting `" + optionName + "` (from " + method.display + ")", expression.pos);
		final result = settingType(method.result, "Setting `" + optionName + "` (from the return of " + method.display + ")", expression.pos);
		if (type != result) {
			Context.error(label + " callback " + method.display + " accepts " + type + " but returns " + result + "; it must return the " + type
				+ " value to store",
				expression.pos);
		}
		return {
			className: method.className,
			methodName: method.methodName,
			parameters: [{name: argument.name, type: type}],
			returnType: result,
			location: method.location
		};
	}

	/** The setting types this profile stores and renders. Typedefs are followed one level at a time, so `Null` is seen before it is unwrapped. */
	static function settingType(type:Type, role:String, position:Position):PluginHookValue {
		return switch type {
			case TAbstract(reference, _) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				Context.error(role + " must not be nullable", position);
			case TMono(reference):
				final bound = reference.get();
				bound == null ? Context.error(role + " type is not known yet; annotate it", position) : settingType(bound, role, position);
			case TLazy(resolve):
				settingType(resolve(), role, position);
			case TType(_, _):
				settingType(Context.follow(type, true), role, position);
			case TInst(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "String"):
				HookString;
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Bool"):
				HookBool;
			case other:
				Context.error(role
					+ " has type "
					+ TypeTools.toString(other)
					+ ", which is not a setting type in this profile; use String for a text field or Bool for a checkbox",
					position);
		};
	}

	static function capabilityConstant(expression:Expr):String {
		switch expression.expr {
			case EConst(CString(_, _)):
				Context.error("SettingsPage.options capability must be a SettingsCapability constant, such as SettingsCapability.ManageOptions, not a string: only reviewed capabilities are admitted",
					expression.pos);
			case _:
		}
		final typed = Context.typeExpr({expr: ECheckType(expression, macro :wordpresshx.WordPress.SettingsCapability), pos: expression.pos});
		final value = constantString(typed);
		if (value == null) {
			Context.error("SettingsPage.options capability must be a SettingsCapability constant, such as SettingsCapability.ManageOptions", expression.pos);
		}
		if (PluginPlanRules.SETTINGS_CAPABILITIES.indexOf(value) < 0) {
			Context.error("SettingsPage.options capability must be Capability.ManageOptions, not `"
				+ value
				+ "`: options.php, which saves every settings page, checks manage_options",
				expression.pos);
		}
		return value;
	}

	static function constantString(expression:TypedExpr):Null<String> {
		return switch expression.expr {
			case TConst(TString(value)): value;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null) | TBlock([inner]): constantString(inner);
			case _: null;
		};
	}

	static function requiredField(fields:Map<String, Expr>, name:String):Expr {
		final value = fields.get(name);
		if (value == null) {
			Context.error("SettingsPage.options requires " + name, Context.currentPos());
		}
		return value;
	}

	static function literalText(expression:Expr, label:String):String {
		return switch expression.expr {
			case EConst(CString(value, _)): value;
			case _: Context.error(label + " must be a literal string", expression.pos);
		};
	}

	/** WordPress prints menu titles and field labels as HTML, so they are plain text in a closed alphabet. */
	static function displayText(expression:Expr, label:String):String {
		final value = literalText(expression, label);
		if (!PluginPlanRules.validDisplayText(value)) {
			Context.error(label
				+ " is printed by WordPress as HTML; use 1 to 100 letters, digits, spaces, or . , : ; ! ? ( ) ' _ / -, with no leading or trailing space",
				expression.pos);
		}
		return value;
	}

	/** A rejected value as it appears in a one-line diagnostic: backslashes and line breaks written as escapes. */
	static function shown(value:String):String {
		return value.split("\\")
			.join("\\\\")
			.split("\n")
			.join("\\n")
			.split("\r")
			.join("\\r")
			.split("\t")
			.join("\\t");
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

	static function collectHooks(expression:Expr):Array<Collected<PluginHook>> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: Context.error("WordPress.plugin hooks must be an inline array of Hook.action and Hook.filter calls", expression.pos);
		};
		final hooks:Array<Collected<PluginHook>> = [];
		for (entry in entries) {
			if (!isRegistrationCall(entry)) {
				Context.error("Each WordPress.plugin hooks entry must be exactly one Hook.action or Hook.filter call", entry.pos);
			}
			final before = hooks.length;
			hookCollection = hooks;
			final typed = Context.typeExpr(entry);
			hookCollection = null;
			if (hooks.length != before + 1 || !isRegistrationMarker(typed)) {
				Context.error("Each WordPress.plugin hooks entry must be exactly one Hook.action or Hook.filter call", entry.pos);
			}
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

	public static function collectHook(isFilter:Bool, hook:Expr, callback:Expr, priority:Null<Expr>):Expr {
		final label = isFilter ? "Hook.filter" : "Hook.action";
		final position = Context.currentPos();
		final hooks = hookCollection;
		if (hooks == null) {
			Context.error(label + " must be listed in WordPress.plugin({hooks: [...]})", position);
		}
		final contract = hookContract(hook, isFilter, label);
		if (contract.isFilter != isFilter) {
			Context.error("`"
				+ contract.name
				+ "` is "
				+ (contract.isFilter ? "a filter; register it with Hook.filter" : "an action; register it with Hook.action"),
				hook.pos);
		}
		final declaration = contract.declaration;
		if (declaration != null) {
			recordContract(contract, declaration, hook.pos);
		}
		final resolvedPriority = priority == null || isNullLiteral(priority) ? 10 : constantPriority(priority);
		final registration:PluginHook = {
			kind: isFilter ? Filter : Action,
			hookName: contract.name,
			priority: resolvedPriority,
			callback: staticCallback(callback, contract, label)
		};
		for (collectedHook in hooks) {
			final existing = collectedHook.value;
			final sameCallback = qualified(existing.callback) == qualified(registration.callback);
			if (sameCallback && existing.hookName == registration.hookName && existing.priority == registration.priority) {
				Context.error("Duplicate hook registration: " + qualified(registration.callback) + " is already registered on `" + registration.hookName
					+ "` at priority " + registration.priority + "; WordPress keeps one entry per callback and priority",
					position);
			}
			if (!sameCallback
				&& PhpTargetRules.adapterMethodKey(existing.callback.methodName) == PhpTargetRules.adapterMethodKey(registration.callback.methodName)) {
				Context.error("Hook callbacks "
					+ qualified(existing.callback)
					+ " and "
					+ qualified(registration.callback)
					+ " would share one PHP adapter method name; PHP method names are case-insensitive, so rename one of them",
					callback.pos);
			}
		}
		hooks.push({value: registration, position: callback.pos});
		return macro wordpresshx.WordPress.HookRegistration.collected;
	}

	/** Type each listed route in source order; that order is the native registration order. */
	static function collectRoutes(expression:Expr):Array<Collected<PluginRoute>> {
		final message = "Each WordPress.plugin routes entry must be exactly one Rest.get call";
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: Context.error("WordPress.plugin routes must be an inline array of Rest.get calls", expression.pos);
		};
		final routes:Array<Collected<PluginRoute>> = [];
		for (entry in entries) {
			if (!isRouteCall(entry)) {
				Context.error(message, entry.pos);
			}
			final before = routes.length;
			routeCollection = routes;
			final typed = Context.typeExpr(entry);
			routeCollection = null;
			if (routes.length != before + 1 || !isRouteMarker(typed)) {
				Context.error(message, entry.pos);
			}
		}
		return routes;
	}

	static function isRouteCall(expression:Expr):Bool {
		return switch expression.expr {
			case EParenthesis(inner): isRouteCall(inner);
			case ECall({expr: EField(_, "get")}, _): true;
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

	public static function collectRoute(method:String, pathExpr:Expr, permissionExpr:Null<Expr>, handlerExpr:Null<Expr>):Expr {
		final label = "Rest." + method.toLowerCase();
		final position = Context.currentPos();
		final routes = routeCollection;
		if (routes == null) {
			Context.error(label + " must be listed in WordPress.plugin({routes: [...]})", position);
		}
		final template = switch pathExpr.expr {
			case EConst(CString(value, _)): value;
			case EObjectDecl(_):
				Context.error(label
					+ " takes the path, the permission, and the handler, such as "
					+ label
					+ "(\"/todos/{id}\", UserCan(EditPosts), Todos.show); the namespace is the plugin's restNamespace",
					pathExpr.pos);
			case _: Context.error(label + " path must be a literal string, such as \"/todos/{id}\"", pathExpr.pos);
		};
		final parts = switch RestRules.template(template) {
			case ValidTemplate(parts): parts;
			case InvalidTemplate(reason): Context.error(label + " path " + template + " " + reason, pathExpr.pos);
		};
		final display = method + " " + restNamespace + template;
		final noHandler = handlerExpr == null || isNullLiteral(handlerExpr);
		if (permissionExpr == null || isNullLiteral(permissionExpr) || (noHandler && !isPermissionExpr(permissionExpr))) {
			Context.error(label
				+ " route "
				+ display
				+ " must declare a permission: WordPress requires a permission_callback for every route. Write "
				+ label
				+ "(path, permission, handler), with Public for a route anyone may call or UserCan(EditPosts) for users with that capability",
				position);
		}
		if (noHandler) {
			Context.error(label
				+ " route "
				+ display
				+ " needs a handler, a public static method that serves it: "
				+ label
				+ "(path, permission, handler)",
				position);
		}
		final permission = routePermission(permissionExpr, label);
		final handler = routeHandler(handlerExpr, label, template, parts, pathExpr.pos);
		final path = RestRules.pattern(parts, name -> switch Lambda.find(handler.parameters, parameter -> parameter.name == name).type {
			case HookInt: RestRules.INT_PATTERN;
			case _: RestRules.STRING_PATTERN;
		});
		final groups = switch RestRules.check(path) {
			case ValidPath(groups): groups;
			case InvalidPath(reason): Context.error(label + " path " + template + " " + reason, pathExpr.pos);
		};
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
			Context.error(label + " path " + template + " has a pattern with a named group; the value is the group, so use (?:...) inside it", pathExpr.pos);
		}
		final key = RestRules.routeKey(restNamespace, path);
		final shape:RouteShape = {display: display, segments: routeSegments(parts, handler.parameters)};
		for (index in 0...routes.length) {
			final existing = routes[index];
			final existingShape = routeShapes[index];
			if (RestRules.routeKey(existing.value.namespace, existing.value.path) == key) {
				Context.error("Duplicate REST route "
					+ display
					+ ": "
					+ existingShape.display
					+ " above matches the same requests, and WordPress would call only the handler registered first",
					position);
			}
			if (covers(existingShape.segments, shape.segments)) {
				Context.error(label
					+ " route "
					+ display
					+ " is unreachable: "
					+ existingShape.display
					+ " above matches every request it matches, and WordPress calls the first route that matches; declare it first",
					position);
			}
		}
		routeShapes.push(shape);
		routes.push({
			value: {
				namespace: restNamespace,
				path: path,
				permission: permission,
				handler: handler
			},
			position: handlerExpr.pos
		});
		return macro wordpresshx.WordPress.RestRoute.collected;
	}

	/** The `restNamespace` option: a literal plugin/version prefix outside WordPress's own namespaces. */
	static function checkedRestNamespace(expression:Expr):String {
		final namespace = switch expression.expr {
			case EConst(CString(value, _)): value;
			case _: Context.error("WordPress.plugin restNamespace must be a literal string, such as \"recipe-cards/v1\"", expression.pos);
		};
		if (!RestRules.validNamespace(namespace)) {
			Context.error("WordPress.plugin restNamespace `"
				+ shown(namespace)
				+
				"` must be lowercase words joined by hyphens, a /, and a version such as v1, as in \"recipe-cards/v1\"; WordPress puts it before every route path",
				expression.pos);
		}
		if (RestRules.coreNamespace(namespace)) {
			Context.error("WordPress.plugin restNamespace `"
				+ namespace
				+
				"` is a namespace in which WordPress 7.0 registers its own routes (wp, oembed, wp-site-health, wp-block-editor, wp-abilities, batch/v1); use one unique to the plugin, such as its slug and /v1",
				expression.pos);
		}
		return namespace;
	}

	static function routePermission(expression:Expr, label:String):PluginRoutePermission {
		final message = label + " permission must be written in place as Public or UserCan(<capability>), such as UserCan(EditPosts)";
		final castAt = castPosition(expression);
		if (castAt != null) {
			Context.error(label
				+
				" permission may not convert a value to a Capability, which would admit any capability name; write a Capability constant, such as UserCan(EditPosts), or UserCan(Capability.custom(\"manage_recipes\"))",
				castAt);
		}
		final typed = Context.typeExpr({expr: ECheckType(expression, macro :wordpresshx.WordPress.Permission), pos: expression.pos});
		return switch unwrap(typed).expr {
			case TField(_, FEnum(owner, field)) if (isApiType(owner.get().module, owner.get().name, "Permission")
				&& field.name == "Public"):
				RoutePublic;
			case TCall({expr: TField(_, FEnum(owner, field))}, [argument])
				if (isApiType(owner.get().module, owner.get().name, "Permission") && field.name == "UserCan"):
				RouteCapability(routeCapability(argument));
			case _:
				Context.error(message, expression.pos);
		};
	}

	/** The name of a `Capability` constant, or of a `Capability.custom` call with a literal name outside the refused names. */
	static function routeCapability(argument:TypedExpr):String {
		final constant = constantString(argument);
		final name = if (constant != null) {
			if (capabilityConstants().indexOf(constant) < 0) {
				Context.error("UserCan needs a Capability constant, such as UserCan(EditPosts), or Capability.custom(\""
					+ shown(constant)
					+ "\") for a capability that the constants do not list",
					argument.pos);
			}
			constant;
		} else {
			switch unwrap(argument).expr {
				case TCall({expr: TField(_, FStatic(owner, field))}, [custom])
					if (isApiType(owner.get().module, owner.get().name, "Capability_Impl_") && field.get().name == "custom"):
					final literal = constantString(custom);
					if (literal == null) {
						Context.error("Capability.custom needs a literal capability name, such as Capability.custom(\"manage_recipes\")", custom.pos);
					}
					literal;
				case _:
					Context.error("UserCan needs a Capability written in place, such as UserCan(EditPosts) or UserCan(Capability.custom(\"manage_recipes\"))",
						argument.pos);
			}
		};
		if (!RestRules.validCapability(name)) {
			Context.error("Capability.custom needs a WordPress capability name of lowercase letters, digits, and underscores, such as \"manage_recipes\", not `"
				+ shown(name)
				+ "`",
				argument.pos);
		}
		final refused = RestRules.refusedCapability(name);
		if (refused != null) {
			Context.error("Capability.custom(\"" + name + "\") is refused: " + refused, argument.pos);
		}
		return name;
	}

	/** How many typedefs one answer may nest: a backstop against a generic typedef that grows without repeating. */
	static inline final MAX_TYPEDEF_DEPTH = 32;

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

	/** The values of the `Capability` constants, read from the enum abstract itself. */
	static function capabilityConstants():Array<String> {
		return switch Context.getType("wordpresshx.WordPress.Capability") {
			case TAbstract(reference, _):
				final impl = reference.get().impl;
				impl == null ? [] : [
					for (field in impl.get().statics.get())
						if (field.meta.has(":enum")) {
							final value = field.expr();
							final name = value == null ? null : constantString(value);
							if (name == null) {
								continue;
							}
							name;
						}
				];
			case _:
				[];
		};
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
		False whenever either route has a raw pattern or a segment this check
		cannot decide.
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

	static function routeHandler(expression:Expr, label:String, template:String, parts:Array<RestTemplatePart>, pathPosition:Position):PluginRouteHandler {
		final method = staticMethod(expression, label + " handler");
		final role = label + " handler " + method.display;
		if (inMarkupPackage(method.className)) {
			Context.error(role
				+ " is in the markup package "
				+ markupPackage()
				+ ", which reflaxe.php compiles for server HXX; a REST handler returns a record, so declare it outside "
				+ markupPackage(),
				expression.pos);
		}
		final pathArguments = leadingArguments(method.arguments, role, "the route's path values", expression.pos);
		final names = [
			for (part in parts)
				switch part {
					case Value(name, _):
						name;
					case Literal(_):
						continue;
				}
		];
		final prefix = optionPrefix(pathPosition);
		for (name in names) {
			if (StringTools.startsWith(name, prefix)) {
				Context.error(label + " path " + template + " names {" + name + "}, but a handler parameter whose name starts with " + prefix
					+ " receives a setting, not a path value; rename the value",
					pathPosition);
			}
			if (!Lambda.exists(method.arguments.slice(0, pathArguments), argument -> argument.name == name)) {
				final known = [for (argument in method.arguments.slice(0, pathArguments)) argument.name];
				Context.error(label
					+ " path "
					+ template
					+ " names {"
					+ name
					+ "}, but "
					+ role
					+ " has no parameter "
					+ name
					+ "; "
					+ (known.length == 0 ? "it takes no path values" : "its path values are " + known.join(", ")),
					pathPosition);
			}
		}
		final parameters:Array<PluginHookParameter> = [];
		for (argument in method.arguments.slice(0, pathArguments)) {
			if (names.indexOf(argument.name) < 0) {
				Context.error(role + " parameter " + argument.name + " is not in the path " + template + "; add {" + argument.name
					+ "} to the path, or remove the parameter",
					expression.pos);
			}
			if (argument.opt) {
				Context.error(role + " parameter " + argument.name + " must be required; WordPress passes every value of the route path", expression.pos);
			}
			if (PhpTargetRules.isSuperglobal(argument.name)) {
				Context.error(role + " parameter " + argument.name + " has the name of a PHP superglobal; rename it and its path value", expression.pos);
			}
			if (PhpTargetRules.REST_ADAPTER_VARIABLES.indexOf(argument.name) >= 0) {
				Context.error(role + " parameter " + argument.name + " is a variable of the generated PHP adapter; rename it and its path value",
					expression.pos);
			}
			parameters.push({name: argument.name, type: pathParameterType(argument.t, role + " parameter " + argument.name, expression.pos)});
		}
		final result = routeResult(method.result, role, expression.pos);
		return {
			className: method.className,
			methodName: method.methodName,
			parameters: parameters.concat(settingArguments(method.arguments.slice(pathArguments), role, expression.pos)),
			response: result.response,
			nullable: result.nullable,
			location: method.location
		};
	}

	/** A route path carries text, so a handler parameter is a non-null `Int` or `String`. */
	static function pathParameterType(type:Type, role:String, position:Position):PluginHookValue {
		return switch type {
			case TAbstract(reference, _) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				Context.error(role + " must not be nullable in this profile", position);
			case TMono(reference):
				final bound = reference.get();
				bound == null ? Context.error(role + " type is not known yet; annotate it", position) : pathParameterType(bound, role, position);
			case TLazy(resolve):
				pathParameterType(resolve(), role, position);
			case TType(_, _):
				pathParameterType(Context.follow(type, true), role, position);
			case TInst(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "String"):
				HookString;
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Int"):
				HookInt;
			case _:
				Context.error(role + " has type " + TypeTools.toString(type) + ", which a route path cannot carry in this profile; use Int or String",
					position);
		};
	}

	/**
		What a route handler returns, and whether it may return null: a
		handler that returns `Null<Record>` answers 404 for null.
	**/
	static function routeResult(result:Type, role:String, position:Position, ?shownResult:String,
			?visiting:Array<String>):{response:PluginResponse, nullable:Bool} {
		// Messages show the return type as written, such as Null<Int>.
		final written = shownResult == null ? TypeTools.toString(result) : shownResult;
		// The typedefs followed so far, for the recursive-type check of responseType.
		final stack = visiting == null ? [] : visiting;
		return switch result {
			case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				final response = handlerResponse(inner, role, position, written, stack);
				switch response {
					case ResponseRecord(_):
					case ResponseValue(_) | ResponseList(_):
						Context.error(role
							+ " returns "
							+ written
							+ ", but only a record may be null, which answers 404; return the Array itself, which WordPress sends as [] when it is empty",
							position);
				}
				{response: response, nullable: true};
			case TMono(reference) if (reference.get() != null):
				routeResult(reference.get(), role, position, written, stack);
			case TLazy(resolve):
				routeResult(resolve(), role, position, written, stack);
			case TType(_, _):
				routeResult(Context.follow(result, true), role, position, written, stack.concat([TypeTools.toString(result)]));
			case _:
				{response: handlerResponse(result, role, position, written, stack), nullable: false};
		};
	}

	/** What a route handler returns: a record or an Array, which WordPress sends as a JSON object or array. `written` is its type as written. */
	static function handlerResponse(result:Type, role:String, position:Position, written:String, stack:Array<String>):PluginResponse {
		final response = responseType(result, role, null, position, written, stack);
		return switch response {
			case ResponseRecord(_) | ResponseList(_):
				response;
			case ResponseValue(_):
				Context.error(role
					+ " returns "
					+ written
					+ "; return a record (an anonymous structure, usually a typedef) or an Array, which WordPress sends as a JSON object or array",
					position);
		};
	}

	/**
		The JSON value of one type in a route response. `place` names it in
		messages, such as "response field posts item", and is null for the
		handler's whole result. Records keep their fields in declaration
		order; enum abstracts over `String` or `Int` are their underlying
		value. Hook arguments and path values never take this route, so they
		stay `String`, `Int`, and `Bool`.
	**/
	static function responseType(type:Type, role:String, place:Null<String>, position:Position, ?written:String, ?visiting:Array<String>):PluginResponse {
		// The typedefs being expanded, outermost first: a typedef that contains
		// itself would expand without end.
		final stack = visiting == null ? [] : visiting;
		final subject = place == null ? role + " returns " + (written == null ? TypeTools.toString(type) : written) + "," : role
			+ " "
			+ place
			+ " type "
			+ TypeTools.toString(type);
		final unencodable = place == null ? subject
			+
			" which has no JSON encoding in this profile; return a record (an anonymous structure, usually a typedef) or an Array of String, Int, Bool, enum abstracts over String or Int, records, and Arrays" : subject
			+ " has no JSON encoding in this profile; use String, Int, Bool, an enum abstract over String or Int, a record, or an Array of them";
		return switch type {
			case TAbstract(reference, _) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				Context.error(place == null ? role + " return may be nullable only once, as Null<Record>; a null result answers 404" : role
					+ " "
					+ place
					+ " must not be nullable; only the whole result may be null, as Null<Record>, which answers 404",
					position);
			case TMono(reference) if (reference.get() == null):
				Context.error(role + " return type is not known yet; annotate it", position);
			case TMono(reference):
				responseType(reference.get(), role, place, position, written, stack);
			case TLazy(resolve):
				responseType(resolve(), role, place, position, written, stack);
			case TType(_, _):
				// The applied type, such as Box<Box<Int>>: a generic typedef may hold itself with other parameters.
				final name = TypeTools.toString(type);
				if (stack.length >= MAX_TYPEDEF_DEPTH) {
					Context.error(role + " answers typedefs nested more than " + MAX_TYPEDEF_DEPTH + " deep" + (place == null ? "" : " at " + place)
						+ "; a REST answer may not grow without end",
						position);
				}
				if (stack.indexOf(name) >= 0) {
					Context.error(role
						+ " answers "
						+ stack.slice(stack.indexOf(name)).concat([name]).join(", which contains ")
						+ (place == null ? "" : " at " + place)
						+ "; a REST answer may not contain its own type",
						position);
				}
				responseType(Context.follow(type, true), role, place, position, written, stack.concat([name]));
			case TInst(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "String"):
				ResponseValue(HookString);
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Int"):
				ResponseValue(HookInt);
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Bool"):
				ResponseValue(HookBool);
			case TAbstract(reference, []) if (reference.get().meta.has(":enum")):
				switch responseType(reference.get().type, role, place, position, null, stack) {
					case ResponseValue(HookString):
						ResponseValue(HookString);
					case ResponseValue(HookInt):
						ResponseValue(HookInt);
					case _:
						Context.error(subject
							+ " is an enum abstract over "
							+ TypeTools.toString(reference.get().type)
							+ "; a response sends an enum abstract over String or Int as its value",
							position);
				}
			case TInst(reference, [item]) if (reference.get().pack.length == 0 && reference.get().name == "Array"):
				ResponseList(responseType(item, role, place == null ? "response item" : place + " item", position, null, stack));
			case TAnonymous(anonymous):
				ResponseRecord(responseFields(anonymous.get().fields.copy(), role, place, position, stack));
			case _:
				Context.error(unencodable, position);
		};
	}

	/**
		The fields of one record of a route response, in declaration order.
		WordPress encodes the generated PHP array as a JSON object.
	**/
	static function responseFields(fields:Array<ClassField>, role:String, place:Null<String>, position:Position,
			stack:Array<String>):Array<PluginResponseField> {
		if (fields.length == 0) {
			Context.error((place == null ? role + " returns a record" : role + " " + place + " is a record")
				+ " without fields; WordPress would send an empty PHP array as [] instead of an object",
				position);
		}
		// Declaration order within a file. Fields from several files, as in
		// {> Post, final score:Int;}, are ordered by the file's path inside its
		// class path, such as wordpresshx/api/Post.hx, which does not depend on
		// where the project or the SDK sits on the machine.
		final keys = [
			for (field in fields)
				field.name => moduleKey(Context.getPosInfos(field.pos).file)
		];
		fields.sort((left, right) -> {
			final leftKey = keys.get(left.name);
			final rightKey = keys.get(right.name);
			return leftKey != rightKey ? (leftKey < rightKey ? -1 : 1) : Context.getPosInfos(left.pos).min - Context.getPosInfos(right.pos).min;
		});
		final response:Array<PluginResponseField> = [];
		for (field in fields) {
			final fieldPlace = (place == null ? "response field " : place + " field ") + field.name;
			if (field.meta.has(":optional")) {
				Context.error(role + " " + fieldPlace + " must not be optional", position);
			}
			switch field.kind {
				case FVar(AccNormal, _):
				case _:
					Context.error(role + " " + fieldPlace + " must be a plain field, not a property or method", position);
			}
			response.push({name: field.name, type: responseType(field.type, role, fieldPlace, position, null, stack)});
		}
		return response;
	}

	/** Resolve a named public static method on a primary class in a project source root. */
	static function staticMethod(expression:Expr, label:String):StaticMethod {
		final typed = Context.typeExpr(expression);
		return switch unwrap(typed).expr {
			case TField(_, FStatic(ownerReference, fieldReference)):
				final owner = ownerReference.get();
				final field = fieldReference.get();
				final className = owner.pack.concat([owner.name]).join(".");
				if (owner.module != className || owner.isPrivate || owner.isExtern || owner.params.length != 0 || !field.isPublic
					|| field.params.length != 0 || owner.meta.has(":native") || field.meta.has(":native")) {
					Context.error(label + " must be a public static method on a primary project class", expression.pos);
				}
				switch field.kind {
					case FMethod(MethNormal):
					case _:
						Context.error(label + " must be a normal static method, not inline, dynamic, or macro", expression.pos);
				}
				final location = sourceLocation(field.pos);
				requireProjectSource(location.path, label + " " + className + "." + field.name, expression.pos);
				final methodName = field.name;
				if (PhpTargetRules.reservedAdapterMethod(methodName)) {
					Context.error(label + " name " + methodName + " is reserved in the generated PHP adapter; rename the method", expression.pos);
				}
				final signature = switch Context.follow(field.type) {
					case TFun(arguments, result): {arguments: arguments, result: result};
					case _: Context.error(label + " must be a statically typed function", expression.pos);
				};
				{
					className: className,
					methodName: methodName,
					display: className + "." + methodName,
					arguments: signature.arguments,
					result: signature.result,
					location: location
				};
			case TFunction(_):
				Context.error(label
					+ " must be a named public static method: WordPress removes a callback by its exact identity, which an anonymous function does not have",
					expression.pos);
			case _:
				Context.error(label + " must be a public static method reference", expression.pos);
		};
	}

	/**
		The contract of a registration's hook reference: a field of `Hooks`,
		whose contract is reviewed, or a static field that `Hook.declareAction`
		or `Hook.declareFilter` initializes, whose contract is checked again
		here, so a reference made another way gets the same checks.
	**/
	static function hookContract(expression:Expr, isFilter:Bool, label:String):HookContract {
		final typed = Context.typeExpr(expression);
		final source = switch unwrap(typed).expr {
			case TField(_, FStatic(owner, field)): reviewedAlias(owner.get(), field.get());
			case _:
				Context.error(label
					+ " requires a hook reference: a field of wordpresshx.CoreHooks, such as CoreHooks.theContent, or a static field declared with "
					+ (isFilter ? "Hook.declareFilter" : "Hook.declareAction"),
					expression.pos);
		};
		final reference = fieldReference(source.field);
		if (reference == null) {
			Context.error("Hook reference " + source.field.name + " is not an ActionHook or FilterHook", expression.pos);
		}
		if (isApiType(source.owner.module, source.owner.name, "Hooks")) {
			return reviewedContract(reference, source.field);
		}
		final declaration = source.owner.pack.concat([source.owner.name, source.field.name]).join(".");
		return declaredContract(reference.isFilter, reference.name, reference.callbackType, declaration, expression.pos, expression.pos);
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
		final initializer = field.expr();
		if (initializer == null) {
			Context.error("Hook reference " + field.name + " is not typed yet", field.pos);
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
				Context.error("Hook reference "
					+ field.name
					+ " must be initialized with "
					+ (isFilter ? "Hook.declareFilter" : "Hook.declareAction")
					+ " and a literal hook name, such as "
					+ (isFilter ? "Hook.declareFilter(\"woocommerce_get_price_html\")" : "Hook.declareAction(\"woocommerce_payment_complete\")"),
					field.pos);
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
			case _: Context.error("Hook reference " + field.name + " has no function contract", field.pos);
		};
	}

	/**
		`Hook.declareAction` and `Hook.declareFilter`: check the contract that
		the type of the initialized field gives, and make the hook reference.
	**/
	public static function declareHook(isFilter:Bool, name:Expr):Expr {
		final label = isFilter ? "Hook.declareFilter" : "Hook.declareAction";
		final position = Context.currentPos();
		final example = isFilter ? "public static final priceHtml:FilterHook<(html:String) -> String> = Hook.declareFilter(\"woocommerce_get_price_html\")" : "public static final orderPaid:ActionHook<(orderId:Int) -> Void> = Hook.declareAction(\"woocommerce_payment_complete\")";
		final hookName = switch name.expr {
			case EConst(CString(value, _)): value;
			case _: Context.fatalError(label + " needs the hook name as a literal string, as in " + example, name.pos);
		};
		final expected = Context.getExpectedType();
		final callbackType = switch expected == null ? null : Context.follow(expected) {
			case TAbstract(reference, [callback]) if (isApiType(reference.get().module, reference.get().name, isFilter ? "FilterHook" : "ActionHook")):
				callback;
			case TAbstract(reference, [_]) if (isApiType(reference.get().module, reference.get().name, isFilter ? "ActionHook" : "FilterHook")):
				Context.fatalError(label
					+ " makes "
					+
					(isFilter ? "a FilterHook, but the field is an ActionHook; use Hook.declareAction" : "an ActionHook, but the field is a FilterHook; use Hook.declareFilter"),
					position);
			case _:
				Context.fatalError(label + " needs the hook's contract as the type of the field it initializes, as in " + example, position);
		};
		declaredContract(isFilter, hookName, callbackType, null, position, name.pos);
		return isFilter ? macro @:privateAccess new wordpresshx.WordPress.FilterHook($name) : macro @:privateAccess new wordpresshx.WordPress.ActionHook($name);
	}

	/**
		Check a contract that the project declares for a hook without a
		reviewed contract. The name uses the hook name alphabet, is not one of
		`PluginPlanRules.UNDECLARABLE_HOOKS`, and is not reviewed in `Hooks`;
		each argument is a named, required String, Int, or Bool; a filter
		passes its filtered value first and returns its type; an action returns
		Void. `declaration` is the declaring field, when known. A broken rule
		ends the compile (`Context.fatalError`): the unfinished field would
		only add errors that point elsewhere.
	**/
	static function declaredContract(isFilter:Bool, name:String, callbackType:Type, declaration:Null<String>, position:Position,
			namePosition:Position):HookContract {
		final label = isFilter ? "Hook.declareFilter" : "Hook.declareAction";
		if (!PluginPlanRules.validHookName(name)) {
			Context.fatalError(label
				+ " hook name `"
				+ shown(name)
				+ "` must use lowercase letters, digits, and underscores, such as \""
				+ (isFilter ? "woocommerce_get_price_html" : "woocommerce_payment_complete")
				+ "\"",
				namePosition);
		}
		if (PluginPlanRules.UNDECLARABLE_HOOKS.indexOf(name) >= 0) {
			Context.fatalError(label
				+ " cannot declare `"
				+ name
				+
				"`: a generated adapter reports a mismatched call with _doing_it_wrong(), which fires `all`, `doing_it_wrong_run` and `doing_it_wrong_trigger_error`, so a callback on one of them would run inside its own report without end",
				namePosition);
		}
		final reviewed = reviewedField(name);
		if (reviewed != null) {
			Context.fatalError("`" + name + "` has a reviewed contract; register Hooks." + reviewed + " instead of declaring it", namePosition);
		}
		// A plugin may replace a generated contract with its own, with a warning;
		// it may not declare a filter whose value is never a String, Int or Bool,
		// nor a core hook as the other kind.
		final core = coreHook(name);
		final generatedField = core == null ? null : core.field;
		if (core != null && (generatedField == null || declaration != "wordpresshx.CoreHooks." + generatedField)) {
			final refusal = core.refusal;
			if (refusal != null) {
				Context.fatalError("`" + name + "` cannot be declared: " + refusal, namePosition);
			}
			if (core.isFilter != isFilter) {
				Context.fatalError("`"
					+ name
					+ "` is a WordPress 7.0 "
					+
					(core.isFilter ? "filter, and an action adapter would make apply_filters return null; declare it with Hook.declareFilter" : "action; declare it with Hook.declareAction"),
					namePosition);
			}
			final caution = core.caution;
			// Warn where the hook is declared, not again where the field is registered.
			if (declaration == null && generatedField != null) {
				Context.warning("`" + name + "` has a generated WordPress 7.0 contract, CoreHooks." + generatedField + " " + core.signature
					+ "; this declaration replaces it in this plugin",
					namePosition);
			} else if (declaration == null && caution != null) {
				Context.warning("`"
					+ name
					+ "` has no generated WordPress 7.0 contract, because scripts/wordpress-hooks/overrides.json removes it: "
					+ caution
					+ " This declaration is the plugin's own contract",
					namePosition);
			}
		}
		final role = label + " `" + name + "`";
		final signature = switch Context.follow(callbackType) {
			case TFun(arguments, result): {arguments: arguments, result: result};
			case _: Context.fatalError(role + " contract must be a function type, such as (html:String) -> String", position);
		};
		final names = new Map<String, Bool>();
		for (index in 0...signature.arguments.length) {
			final argument = signature.arguments[index];
			if (argument.name.length == 0) {
				Context.fatalError(role
					+ " contract argument "
					+ (index + 1)
					+ " has no name; name each argument, as in "
					+ (isFilter ? "(label:String, count:Int) -> String" : "(orderId:Int, paid:Bool) -> Void"),
					position);
			}
			if (names.exists(argument.name)) {
				Context.fatalError(role + " contract names two arguments " + argument.name, position);
			}
			names.set(argument.name, true);
			if (argument.opt) {
				Context.fatalError(role
					+ " contract argument "
					+ argument.name
					+ " must not be optional; declare the arguments that every caller passes and leave out the ones after them",
					position);
			}
			declaredValueType(argument.t, role + " contract argument " + argument.name, position);
		}
		if (isFilter) {
			if (signature.arguments.length == 0) {
				Context.fatalError(role + " contract takes no arguments, but a filter passes the filtered value first, as in (html:String) -> String",
					position);
			}
			final filtered = signature.arguments[0];
			final filteredType = declaredValueType(filtered.t, role + " contract argument " + filtered.name, position);
			if (!exactly(signature.result, type -> markupParameterType(type) == filteredType)) {
				Context.fatalError(role
					+ " contract returns "
					+ TypeTools.toString(signature.result)
					+ ", but a filter returns its filtered value, the first argument "
					+ filtered.name
					+ ":"
					+ filteredType,
					position);
			}
		} else if (!isVoid(signature.result)) {
			Context.fatalError(role + " contract returns " + TypeTools.toString(signature.result) + ", but an action returns Void", position);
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
	**/
	static function declaredValueType(type:Type, role:String, position:Position):PluginHookValue {
		final value = exactly(type, candidate -> markupParameterType(candidate) != null) ? markupParameterType(type) : null;
		if (value != null) {
			return value;
		}
		if (isServerMarkup(type)) {
			return Context.fatalError(role
				+
				" cannot be ServerMarkup: WordPress and other plugins can pass any string to a hook, so the callback would trust unescaped HTML; declare a String",
				position);
		}
		return Context.fatalError(role + " type " + TypeTools.toString(type) + " has no native PHP type in this profile; use String, Int, or Bool", position);
	}

	/**
		`CoreHooks` as read once: its fields by name, the kind of each hook
		without a contract, the reasons of the filters it refuses or whose
		contract an override removes, and the file it came from. A compile
		server keeps this across compiles; wphx writes the API to a new
		directory for each build, so another file means another `CoreHooks`.
	**/
	static var coreIndex:Null<{
		source:String,
		fields:Map<String, ClassField>,
		withoutContract:Map<String, Bool>,
		refused:Map<String, String>,
		overridden:Map<String, String>
	}>;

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
		final core = switch Context.getType("wordpresshx.CoreHooks") {
			case TInst(reference, _): reference.get();
			case _: return null;
		};
		final source = Context.getPosInfos(core.pos).file;
		final cached = coreIndex;
		final index = if (cached != null && cached.source == source) {
			cached;
		} else {
			final fields = new Map<String, ClassField>();
			final withoutContract = new Map<String, Bool>();
			final refused = new Map<String, String>();
			final overridden = new Map<String, String>();
			for (field in core.statics.get()) {
				fields.set(field.name, field);
				final reasons = field.name == "refusedFilters" ? refused : field.name == "overriddenFilters" ? overridden : null;
				final kinds = field.name == "filtersWithoutContract" || field.name == "actionsWithoutContract";
				final initializer = reasons != null || kinds ? field.expr() : null;
				switch initializer == null ? null : initializer.expr {
					case TArrayDecl(names):
						for (listed in names) {
							switch listed.expr {
								case TConst(TString(value)) if (reasons != null):
									// "<hook>: <reason>"
									final colon = value.indexOf(": ");
									reasons.set(value.substr(0, colon), value.substr(colon + 2));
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
				overridden: overridden
			};
		};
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
							"(" + [for (argument in arguments) argument.name + ":" + TypeTools.toString(argument.t)].join(", ") + ") -> " +
								TypeTools.toString(result);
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
		Add a declared contract to the plan once. Two fields that declare one
		hook could give it two contracts, so the second is refused.
	**/
	static function recordContract(contract:HookContract, declaration:String, position:Position):Void {
		for (existing in declaredContracts) {
			if (existing.contract.hookName == contract.name) {
				if (existing.declaration != declaration) {
					Context.error("`"
						+ contract.name
						+ "` is declared twice, by "
						+ existing.declaration
						+ " and "
						+ declaration
						+ "; declare a hook once and register each callback on that field",
						position);
				}
				return;
			}
		}
		final role = "Hook contract " + contract.name;
		declaredContracts.push({
			declaration: declaration,
			contract: {
				kind: contract.isFilter ? Filter : Action,
				hookName: contract.name,
				parameters: [
					for (argument in contract.arguments)
						{name: argument.name, type: nativeType(argument.t, role + " argument " + argument.name, position)}
				]
			}
		});
	}

	/** Expand every `Hooks` contract into a data row with native type names. */
	public static function contractRows():Expr {
		final hooks = switch Context.getType("wordpresshx.WordPress.Hooks") {
			case TInst(reference, _): reference.get();
			case _: Context.error("wordpresshx.WordPress.Hooks is not a class", Context.currentPos());
		};
		final rows:Array<Expr> = [];
		for (field in hooks.statics.get()) {
			final reference = fieldReference(field);
			if (reference == null) {
				continue;
			}
			final contract = reviewedContract(reference, field);
			final role = "Hook contract " + contract.name;
			final parameters = [
				for (argument in contract.arguments)
					macro $v{contractType(argument.t, role + " argument " + argument.name, field.pos)}
			];
			final result:String = contract.isFilter ? nativeType(contract.result, role + " result", field.pos) : HookVoid;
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
	static function contractType(type:Type, role:String, position:Position):String {
		return switch Context.follow(type, true) {
			case TInst(reference, []) if (reference.get().module == "wordpresshx.WordPress"
				&& reference.get().isExtern
				&& reference.get().meta.has(":native")):
				switch reference.get().meta.extract(":native")[0].params {
					case [{expr: EConst(CString(name, _))}]: name;
					case _: Context.error(role + " has no literal native class name", position);
				}
			case _:
				nativeType(type, role, position);
		};
	}

	static function staticCallback(expression:Expr, contract:HookContract, label:String):PluginHookCallback {
		final method = staticMethod(expression, label + " callback");
		return {
			className: method.className,
			methodName: method.methodName,
			parameters: checkParameters(method.arguments, contract, label, method.display, expression.pos),
			returnType: checkResult(method.result, contract, label, method.display, expression.pos, inMarkupPackage(method.className)),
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
		wires to the package, the render function of each dynamic block, and
		the intro of each settings page. The plan comes from the stock compile,
		which saw only signatures (and a project macro can rewrite it); a
		render function comes from the editor compile, which only read its
		name, and the settings it takes come from the plan. The generated PHP
		returns or prints each function's result as is, so each must exist
		here as a public static method that returns exactly ServerMarkup and
		takes exactly the planned parameters.

		`wordpress-hx-markup-callbacks` lists hook callbacks as
		`<class>.<method>(<name>:<type>,...)`; `wordpress-hx-block-renders`
		lists render functions as `<block name>=<class>.<method>(...)`, where
		the parameters are the block's attributes in declaration order and
		then the settings the plan records for it; and
		`wordpress-hx-settings-intros` lists intros as
		`<page slug>=<class>.<method>(...)`, where the parameters are the
		page's settings in the order it lists them. Entries are separated by
		`;`.
	**/
	public static function checkMarkupCallbacks():Void {
		final hooks = plannedMarkupFunctions("wordpress-hx-markup-callbacks", null, _ -> HookCaller, false);
		final renders = plannedMarkupFunctions("wordpress-hx-block-renders", PluginPlanRules.validBlockName, block -> BlockCaller(block), false);
		final intros = plannedMarkupFunctions("wordpress-hx-settings-intros", PluginPlanRules.validSlug, slug -> SettingsPageCaller(slug), false);
		final planned = hooks.concat(renders).concat(intros);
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
		or an inlined constant such as `Posts.MAX_LIMIT`, does not (reflaxe.php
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
				Context.fatalError(ownerPath
					+ " uses "
					+ usedPath
					+ ", but reflaxe.php compiles "
					+ ownerPath
					+ " into the plugin's public PHP, and wordpresshx.api runs only in code that stock Haxe compiles. "
					+ "Call it from a hook callback, route handler or settings sanitizer; a markup function receives WordPress data "
					+ "only as parameters (block attributes and settings) for now",
					expression.pos);
			}
			if (project.exists(usedPath) && !StringTools.startsWith(usedPath, markupPackage + ".")) {
				final use = apiUse(usedPath, project, reached);
				if (use != null) {
					final location = PositionTools.toLocation(use.position);
					Context.fatalError(ownerPath
						+ " uses "
						+ usedPath
						+ ", which uses "
						+ use.api
						+ " ("
						+ use.owner
						+ ", line "
						+ location.range.start.line
						+ "). reflaxe.php compiles everything a markup-package function uses into the plugin's public PHP, and "
						+ "wordpresshx.api runs only in code that stock Haxe compiles. Do not call "
						+ usedPath
						+ " from the markup package; a markup function receives WordPress data only as parameters "
						+ "(block attributes and settings) for now",
						expression.pos);
				}
			}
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
		The settings each dynamic block's render function takes after the
		block's attributes. `wphx` types the editor entry before this stock
		compile and lists its render functions in `wordpress-hx-block-renders`,
		in the format checkMarkupCallbacks reads; this compile sees their
		signatures (markupLane). Only the settings are decided here: the
		reflaxe.php compile checks the whole signature against the attributes
		and the settings this records. A render function this compile cannot
		find is recorded without settings and left to that check.
	**/
	static function collectBlockRenders(position:Position):Array<PluginRenderSettings> {
		final renders:Array<PluginRenderSettings> = [];
		for (planned in plannedMarkupFunctions("wordpress-hx-block-renders", PluginPlanRules.validBlockName, block -> BlockCaller(block), false)) {
			final block = switch planned.caller {
				case BlockCaller(name): name;
				case HookCaller | SettingsPageCaller(_): Context.error("wordpress-hx-block-renders lists a function that is not a render function", position);
			};
			final field = staticField(planned.className, planned.methodName);
			final arguments = switch field == null ? null : Context.follow(field.type) {
				case TFun(values, _): values;
				case _: [];
			};
			var settings:Array<PluginHookParameter> = [];
			if (field != null && arguments.length > 0) {
				final role = "Render function " + planned.className + "." + planned.methodName + " (dynamic block " + block + ")";
				final attributes = leadingArguments(arguments, role, "the block's attributes", field.pos);
				settings = settingArguments(arguments.slice(attributes), role, field.pos);
			}
			renders.push({
				block: block,
				className: planned.className,
				methodName: planned.methodName,
				settings: settings
			});
		}
		return renders;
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
		`:<result type>`.
	**/
	static function plannedMarkupFunctions(define:String, key:Null<String->Bool>, caller:String->MarkupCaller, results:Bool):Array<PlannedMarkupFunction> {
		final value = Context.definedValue(define);
		if (value == null || value.length == 0) {
			return [];
		}
		final pattern = ~/^(?:([a-z0-9][a-z0-9\/-]*)=)?([A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*)\.([A-Za-z_][A-Za-z0-9_]*)\(((?:[A-Za-z_][A-Za-z0-9_]*:(?:String|Int|Bool)(?:,[A-Za-z_][A-Za-z0-9_]*:(?:String|Int|Bool))*)?)\)(?::(String|Int|Bool|Void))?$/;
		return [
			for (entry in value.split(";")) {
				final matched = pattern.match(entry);
				final prefix = matched ? pattern.matched(1) : null;
				final result = matched ? pattern.matched(5) : null;
				if (!matched || (prefix != null) != (key != null) || (key != null && !key(prefix)) || (result != null && !results)) {
					Context.fatalError(define + " has an invalid entry: " + entry, Context.currentPos());
				}
				final listed = pattern.matched(4);
				final parameters:Array<PluginHookParameter> = [];
				if (listed.length > 0) {
					for (parameter in listed.split(",")) {
						final parts = parameter.split(":");
						final type = switch parts[1] {
							case "String": HookString;
							case "Int": HookInt;
							case "Bool": HookBool;
							case other: Context.fatalError(define + " has an invalid type " + other + " in " + entry, Context.currentPos());
						};
						parameters.push({name: parts[0], type: type});
					}
				}
				{
					caller: caller(prefix),
					className: pattern.matched(2),
					methodName: pattern.matched(3),
					parameters: parameters,
					result: switch result {
						case null: null;
						case "String": HookString;
						case "Int": HookInt;
						case "Bool": HookBool;
						case "Void": HookVoid;
						case other: Context.fatalError(define + " has an invalid result type " + other + " in " + entry, Context.currentPos());
					}
				};
			}
		];
	}

	static function checkMarkupCallback(planned:PlannedMarkupFunction, types:Array<ModuleType>):Void {
		final className = planned.className;
		final methodName = planned.methodName;
		final parameters = planned.parameters;
		final signature = className
			+ "."
			+ methodName
			+ "("
			+ [for (parameter in parameters) parameter.name + ":" + parameter.type].join(", ") + "):ServerMarkup";
		final subject = switch planned.caller {
			case HookCaller: "The plugin plan wires the hook callback " + signature;
			case BlockCaller(block): "The dynamic block " + block + " renders with " + signature;
			case SettingsPageCaller(slug): "The settings page " + slug + " prints its intro with " + signature;
		};
		var owner:Null<ClassType> = null;
		for (type in types) {
			switch type {
				case TClassDecl(reference) if (reference.get().pack.concat([reference.get().name]).join(".") == className):
					owner = reference.get();
				case _:
			}
		}
		if (owner == null) {
			Context.error(subject + ", but the markup package has no class " + className, Context.currentPos());
			return;
		}
		final field = Lambda.find(owner.statics.get(), candidate -> candidate.name == methodName);
		if (field == null) {
			Context.error(subject + ", but " + className + " has no static method " + methodName, owner.pos);
			return;
		}
		// The adapter calls the PHP class and method named after the Haxe path, so
		// nothing may rename either one (the stock compile applies the same rules to
		// hook callbacks it types; a render function is typed only here).
		if (owner.module != className || owner.isPrivate || owner.isExtern || owner.params.length != 0 || owner.meta.has(":native")
			|| field.params.length != 0 || field.meta.has(":native")) {
			Context.error(subject
				+ ", but "
				+ className
				+ "."
				+ methodName
				+ " is not a method of a primary, non-extern, non-generic class without @:native, so the generated PHP may not name it as the adapter does",
				field.pos);
			return;
		}
		for (type in types) {
			switch type {
				case TClassDecl(reference):
					final other = reference.get();
					if (other != owner && nativeName(other.meta) == className) {
						Context.error(subject + ", but another class takes the name " + className + " with @:native", other.pos);
					}
					if (other == owner) {
						for (candidate in other.statics.get().concat(other.fields.get())) {
							final renamed = nativeName(candidate.meta);
							if (candidate != field && renamed != null && renamed.toLowerCase() == methodName.toLowerCase()) {
								Context.error(subject + ", but " + className + "." + candidate.name + " takes the PHP name " + methodName + " with @:native",
									candidate.pos);
							}
						}
					}
				case _:
			}
		}
		final normal = switch field.kind {
			case FMethod(MethNormal): true;
			case _: false;
		};
		final matches = switch Context.follow(field.type) {
			case TFun(arguments, result) if (normal
				&& field.isPublic
				&& arguments.length == parameters.length
				&& exactly(result, isServerMarkup)):
				var same = true;
				for (index in 0...arguments.length) {
					same = same
						&& !arguments[index].opt
						&& arguments[index].name == parameters[index].name
						&& exactly(arguments[index].t, type -> markupParameterType(type) == parameters[index].type);
				}
				same;
			case _: false;
		};
		if (!matches) {
			final rule = switch planned.caller {
				case HookCaller: "; the adapter returns its result to WordPress unchanged, so it must be a public static method that returns ServerMarkup with exactly these parameters";
				case BlockCaller(_): "; the render adapter passes it the block's attributes and returns its result to WordPress unchanged, so it must be a public static method that returns ServerMarkup and takes one parameter per attribute, with the attribute's name and type, in the order the attribute class declares them, and then each setting the plugin plan records for it, named after its option and with its type";
				case SettingsPageCaller(_): "; the page passes it the value of each setting and prints its result unchanged, so it must be a public static method that returns ServerMarkup and takes one parameter per setting, named after its option and with its type, in the order the page lists the settings";
			};
			Context.error(subject + ", but reflaxe.php compiles " + className + "." + methodName + " as " + TypeTools.toString(field.type) + rule, field.pos);
			return;
		}
		for (parameter in parameters) {
			if (PhpTargetRules.isSuperglobal(parameter.name)) {
				Context.error(subject
					+ ", but parameter "
					+ parameter.name
					+ " has the name of a PHP superglobal, which PHP does not allow as a parameter; rename it",
					field.pos);
			}
		}
	}

	/**
		Check, inside the private stock compile, every Haxe method that a
		generated adapter calls with named values: the hook callbacks outside
		the markup package, the route handlers, and the sanitize callbacks. The
		plan names their parameters, and an adapter passes a setting for a
		parameter named with the option prefix and a WordPress value
		otherwise, so each method must take exactly the planned parameters,
		by name and by type. A hook or sanitize callback must also return the
		planned type: a filter adapter returns its callback's result, and an
		action adapter drops it. A rewritten plan that renames a WordPress
		argument to a setting, swaps two settings of one type, or turns a
		filter into an action fails here at the method.
		`wordpress-hx-private-callbacks` lists them as
		`<class>.<method>(<name>:<type>,...)`, followed by `:<result type>` for
		a hook or sanitize callback, separated by `;`.
	**/
	public static function checkPrivateCallbacks():Void {
		final planned = plannedMarkupFunctions("wordpress-hx-private-callbacks", null, _ -> HookCaller, true);
		final responses = plannedResponses();
		if (planned.length == 0 && responses.length == 0) {
			return;
		}
		Context.onAfterTyping(types -> {
			for (entry in planned) {
				checkPrivateCallback(entry, types);
			}
			for (entry in responses) {
				checkPrivateResponse(entry.handler, entry.answer, types);
			}
		});
	}

	/**
		The entries of `wordpress-hx-private-responses`, each
		`<class>.<method>=<answer>`, separated by `;`: the answer the plan
		records for a route handler, written by `RestRules.responseSignature`.
	**/
	static function plannedResponses():Array<{handler:String, answer:String}> {
		final value = Context.definedValue("wordpress-hx-private-responses");
		if (value == null || value.length == 0) {
			return [];
		}
		return [
			for (entry in value.split(";")) {
				final split = entry.indexOf("=");
				if (split < 1 || !PluginPlanRules.haxeTypePath(entry.substring(0, split))) {
					Context.fatalError("wordpress-hx-private-responses has an invalid entry: " + entry, Context.currentPos());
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
	static function checkPrivateResponse(handler:String, answer:String, types:Array<ModuleType>):Void {
		final split = handler.lastIndexOf(".");
		final className = handler.substring(0, split);
		final methodName = handler.substring(split + 1);
		final subject = "The plugin plan has the REST adapter check " + handler + " for the answer " + answer;
		var owner:Null<ClassType> = null;
		for (type in types) {
			switch type {
				case TClassDecl(reference) if (reference.get().pack.concat([reference.get().name]).join(".") == className):
					owner = reference.get();
				case _:
			}
		}
		if (owner == null) {
			Context.error(subject + ", but the private compile has no class " + className, Context.currentPos());
			return;
		}
		final field = Lambda.find(owner.statics.get(), candidate -> candidate.name == methodName);
		if (field == null) {
			Context.error(subject + ", but " + className + " has no static method " + methodName, owner.pos);
			return;
		}
		final result = switch Context.follow(field.type) {
			case TFun(_, returned): returned;
			case _:
				Context.error(subject + ", but " + handler + " is not a function", field.pos);
				return;
		};
		final real = routeResult(result, "Rest.get handler " + handler, field.pos);
		final actual = RestRules.responseSignature(real.response, real.nullable);
		if (actual != answer) {
			Context.error(subject
				+ ", but "
				+ handler
				+ " returns "
				+ actual
				+ "; the adapter checks each answer against the planned type, so it must be the type the method returns",
				field.pos);
		}
	}

	static function checkPrivateCallback(planned:PlannedMarkupFunction, types:Array<ModuleType>):Void {
		final signature = planned.className
			+ "."
			+ planned.methodName
			+ "("
			+ [for (parameter in planned.parameters) parameter.name + ":" + parameter.type].join(", ") + ")";
		final subject = "The plugin plan has the adapter call " + signature;
		var owner:Null<ClassType> = null;
		for (type in types) {
			switch type {
				case TClassDecl(reference) if (reference.get().pack.concat([reference.get().name]).join(".") == planned.className):
					owner = reference.get();
				case _:
			}
		}
		if (owner == null) {
			Context.error(subject + ", but the private compile has no class " + planned.className, Context.currentPos());
			return;
		}
		final field = Lambda.find(owner.statics.get(), candidate -> candidate.name == planned.methodName);
		if (field == null) {
			Context.error(subject + ", but " + planned.className + " has no static method " + planned.methodName, owner.pos);
			return;
		}
		final matches = switch Context.follow(field.type) {
			case TFun(arguments, _) if (arguments.length == planned.parameters.length):
				var same = true;
				for (index in 0...arguments.length) {
					same = same
						&& !arguments[index].opt
						&& arguments[index].name == planned.parameters[index].name
						&& exactly(arguments[index].t, type -> markupParameterType(type) == planned.parameters[index].type);
				}
				same;
			case _: false;
		};
		if (!matches) {
			Context.error(subject
				+ ", but "
				+ planned.className
				+ "."
				+ planned.methodName
				+ " is "
				+ TypeTools.toString(field.type)
				+
				"; the adapter passes each value by the planned parameter's name (a setting for a name with the option prefix), so the parameters must match in name, type, and order",
				field.pos);
			return;
		}
		final result = planned.result;
		final returns = switch Context.follow(field.type) {
			case TFun(_, type): result == null || (result == HookVoid ? isVoid(type) : exactly(type, candidate -> markupParameterType(candidate) == result));
			case _: false;
		};
		if (!returns) {
			Context.error(subject
				+ " for a "
				+ result
				+ " result, but "
				+ planned.className
				+ "."
				+ planned.methodName
				+ " is "
				+ TypeTools.toString(field.type)
				+ "; a filter adapter returns the callback's result and an action adapter drops it, so the return type must match the plan",
				field.pos);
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
					field.access.remove(AInline);
					fn.expr = {expr: EThrow(macro "compiled by reflaxe.php"), pos: field.pos};
				case _:
			}
		}
		return fields;
	}

	static function checkMarkupBoundary(pack:String, types:Array<ModuleType>):Void {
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
		Context.error(ownerPath
			+ " uses "
			+ usedPath
			+ ", but the markup package "
			+ pack
			+ " is compiled by reflaxe.php into the plugin's public PHP; only a hook registration in WordPress.plugin and code inside "
			+ pack
			+ " may use it",
			position);
	}

	static function inSourceRoot(path:String, roots:Array<String>):Bool {
		return PluginPlanRules.inSourceRoot(portablePath(path), roots);
	}

	/** Callbacks must live in a project source root, where the wphx build compiles and packages them. */
	static function requireProjectSource(path:String, subject:String, position:Position):Void {
		final roots = requiredDefine("wordpress-hx-source-roots", position).split(",");
		if (!inSourceRoot(path, roots)) {
			Context.error(subject + " must be declared in a project source root (" + roots.join(", ") + ")", position);
		}
	}

	/** A hook callback takes a prefix of the hook's arguments, then the settings it reads (settingArguments). */
	static function checkParameters(arguments:Array<{name:String, opt:Bool, t:Type}>, contract:HookContract, label:String, display:String,
			position:Position):Array<PluginHookParameter> {
		final role = label + " callback " + display;
		final hookArguments = leadingArguments(arguments, role, "the hook's own arguments", position);
		if (hookArguments > contract.arguments.length) {
			// A declared contract says what the code firing the hook passes; WordPressHx did not review it.
			final declaration = contract.declaration;
			final generated = declaration != null && StringTools.startsWith(declaration, "wordpresshx.CoreHooks.");
			final passer = if (declaration == null) {
				"WordPress";
			} else if (generated) {
				"the generated contract " + declaration.substr("wordpresshx.".length);
			} else {
				"the contract declared by " + declaration;
			};
			Context.error(role
				+ " accepts "
				+ count(hookArguments, "argument")
				+ ", but "
				+ passer
				+ " passes at most "
				+ count(contract.arguments.length, "argument")
				+ " to `"
				+ contract.name
				+ "` "
				+ contractSignature(contract)
				+ (generated ? "; its documentation names the arguments it leaves out" : ""),
				position);
		}
		if (contract.isFilter && hookArguments == 0) {
			final filtered = contract.arguments[0].name + ":" + TypeTools.toString(contract.arguments[0].t);
			if (arguments.length > 0) {
				// A setting cannot stand in for the filtered value, whatever its type.
				Context.error(role
					+ " parameter "
					+ arguments[0].name
						+ " starts with "
						+ optionPrefix(position)
						+ ", so it receives a setting, but `"
						+ contract.name
						+ "` passes the filtered value `"
						+ filtered
						+ "` first; name the first parameter without that prefix",
					position);
			}
			Context.error(role + " must accept the filtered value `" + filtered + "` as its first parameter", position);
		}
		final parameters:Array<PluginHookParameter> = [];
		for (index in 0...hookArguments) {
			final argument = arguments[index];
			final expected = contract.arguments[index];
			if (argument.opt) {
				Context.error(label
					+ " callback "
					+ display
					+ " parameter "
					+ argument.name
					+ " must be required; WordPress passes an exact prefix of the hook arguments",
					position);
			}
			if (PhpTargetRules.isSuperglobal(argument.name)) {
				Context.error(label
					+ " callback "
					+ display
					+ " parameter "
					+ argument.name
					+ " has the name of a PHP superglobal, which PHP does not allow as a parameter; rename it",
					position);
			}
			final type = nativeType(argument.t, label + " callback " + display + " parameter " + argument.name, position);
			if (!Context.unify(expected.t, argument.t)) {
				Context.error(label + " callback " + display + " parameter " + argument.name + " has type " + type + ", but `" + contract.name + "` passes "
					+ expected.name + ":" + TypeTools.toString(expected.t) + " at position " + (index + 1),
					position);
			}
			parameters.push({name: argument.name, type: type});
		}
		// A setting parameter takes the place of the hook argument at its
		// position. When the contract gives that argument the same name, the
		// callback reads the stored option where its author meant the argument.
		for (index in hookArguments...arguments.length) {
			if (index < contract.arguments.length && contract.arguments[index].name == arguments[index].name) {
				Context.error(role
					+ " parameter "
					+ arguments[index].name + " receives the setting " + arguments[index].name
						+ ", but `"
						+ contract.name
						+ "` passes an argument of that name at position "
						+ (index + 1)
						+ "; rename the parameter, or the argument in the contract: a parameter whose name starts with "
						+ optionPrefix(position)
						+ " always receives a setting",
					position);
			}
		}
		return parameters.concat(settingArguments(arguments.slice(hookArguments), role, position));
	}

	/**
		`<plugin slug with underscores>_`, the prefix of every option the
		plugin owns. A hook callback, route handler, or render function
		parameter whose name starts with it receives that setting.
	**/
	static function optionPrefix(position:Position):String {
		return PluginPlanRules.optionPrefix(requiredDefine("wordpress-hx-project-id", position));
	}

	/**
		How many parameters come before the first one whose name starts with
		the option prefix. WordPress (or the block) fills those; the generated
		adapter fills the rest with settings, so every later parameter must be
		a setting too and the split by name is never ambiguous.
	**/
	static function leadingArguments(arguments:Array<{name:String, opt:Bool, t:Type}>, role:String, leading:String, position:Position):Int {
		final prefix = optionPrefix(position);
		var count = 0;
		while (count < arguments.length && !StringTools.startsWith(arguments[count].name, prefix)) {
			count++;
		}
		for (index in count...arguments.length) {
			if (!StringTools.startsWith(arguments[index].name, prefix)) {
				Context.error(role
					+ " parameter "
					+ arguments[index].name + " follows the setting parameter " + arguments[count].name
						+ "; "
						+ leading
						+ " come first and the settings after them, because a parameter whose name starts with "
						+ prefix
						+ " receives a setting",
					position);
			}
		}
		return count;
	}

	/**
		Parameters named after settings, which the generated adapter fills
		with each setting's stored value as its field shows it: a `String`
		for a text field and a `Bool` for a checkbox. An unknown name or
		another type fails here.
	**/
	static function settingArguments(arguments:Array<{name:String, opt:Bool, t:Type}>, role:String, position:Position):Array<PluginHookParameter> {
		final prefix = optionPrefix(position);
		return [
			for (argument in arguments) {
				final setting = Lambda.find(declaredSettings, candidate -> candidate.name == argument.name);
				if (setting == null) {
					final known = [for (candidate in declaredSettings) candidate.name + ":" + candidate.type];
					Context.error(role
						+ " parameter "
						+ argument.name
						+ " starts with "
						+ prefix
						+ ", so it receives a setting, but the plugin has no setting "
						+ argument.name
						+ "; "
						+ (known.length == 0 ? "it declares no settings" : "its settings are " + known.join(", ")),
						position);
				}
				if (argument.opt) {
					Context.error(role + " parameter " + argument.name + " must be required; the generated adapter always passes the setting", position);
				}
				if (!exactly(argument.t, type -> markupParameterType(type) == setting.type)) {
					Context.error(role
						+ " parameter "
						+ argument.name
						+ " receives the setting "
						+ argument.name
						+ ", which is "
						+ (setting.type == HookBool ? "a checkbox (Bool)" : "a text field (String)")
						+ ", but it is declared "
						+ TypeTools.toString(argument.t),
						position);
				}
				{name: argument.name, type: setting.type};
			}
		];
	}

	static function checkResult(result:Type, contract:HookContract, label:String, display:String, position:Position, markupLane:Bool):PluginHookValue {
		final markup = isServerMarkup(result);
		if (markupLane && !markup) {
			Context.error(label
				+ " callback "
				+ display
				+ " is in the markup package "
				+ markupPackage()
				+ ", so it must return ServerMarkup; move other callbacks out of "
				+ markupPackage(),
				position);
		}
		if (!contract.isFilter) {
			if (!isVoid(result)) {
				Context.error(label + " callback " + display + " must return Void: WordPress ignores the return value of an action callback", position);
			}
			return HookVoid;
		}
		final expected = TypeTools.toString(contract.result);
		if (isVoid(result)) {
			Context.error(label + " callback " + display + " must return the filtered " + expected + " value of `" + contract.name + "`", position);
		}
		if (markup) {
			if (!markupLane) {
				final pack = markupPackage();
				Context.error(label
					+ " callback "
					+ display
					+ " returns ServerMarkup, which only the markup package compiles: "
					+ (pack == null ? "this build has no markup package" : "move it to " + pack),
					position);
			}
			if (!isString(contract.result)) {
				Context.error(label + " callback " + display + " returns ServerMarkup, but `" + contract.name + "` filters a " + expected
					+ " value; ServerMarkup can only replace a String",
					position);
			}
			return HookMarkup;
		}
		final type = nativeType(result, label + " callback " + display + " return", position);
		if (!Context.unify(result, contract.result)) {
			Context.error(label + " callback " + display + " returns " + type + ", but `" + contract.name + "` filters a " + expected + " value", position);
		}
		return type;
	}

	/** The closed Haxe value types the generated public PHP adapter can declare natively. */
	static function nativeType(type:Type, role:String, position:Position):PluginHookValue {
		if (isServerMarkup(type)) {
			Context.error(role
				+
				" cannot be ServerMarkup: WordPress and other plugins can pass any string to a hook, so the callback would trust unescaped HTML; take a String and let server HXX escape it",
				position);
		}
		return switch type {
			case TAbstract(reference, _) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				Context.error(role + " must not be nullable in this profile", position);
			case TMono(reference):
				final bound = reference.get();
				bound == null ? Context.error(role + " type is not known yet; annotate it", position) : nativeType(bound, role, position);
			case TLazy(resolve):
				nativeType(resolve(), role, position);
			case TType(_, _):
				nativeType(Context.follow(type, true), role, position);
			case TInst(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "String"):
				HookString;
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Int"):
				HookInt;
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Bool"):
				HookBool;
			case _:
				Context.error(role + " type " + TypeTools.toString(type) + " has no native PHP type in this profile; use String, Int, or Bool", position);
		};
	}

	static function isVoid(type:Type):Bool {
		return switch Context.follow(type) {
			case TAbstract(reference, []): reference.get().pack.length == 0 && reference.get().name == "Void";
			case _: false;
		};
	}

	static function constantPriority(expression:Expr):Int {
		final typed = Context.typeExpr({expr: ECheckType(expression, macro :wordpresshx.WordPress.Priority), pos: expression.pos});
		final value = constantInt(typed);
		if (value == null) {
			Context.error("Hook priority must be a compile-time constant: an Int literal, Priority.Earliest, Priority.Default, Priority.Late, or Priority.of(<Int literal>)",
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

	static function isApiType(module:String, name:String, expected:String):Bool {
		return module == "wordpresshx.WordPress" && name == expected;
	}

	static function contractSignature(contract:HookContract):String {
		return "(" + [
			for (argument in contract.arguments)
				argument.name + ":" + TypeTools.toString(argument.t)
		].join(", ") + ")";
	}

	static function count(value:Int, noun:String):String {
		return value + " " + noun + (value == 1 ? "" : "s");
	}

	/** A Haxe method as `<class>.<method>`. */
	static function qualified(method:{final className:String; final methodName:String;}):String {
		return method.className + "." + method.methodName;
	}

	static function validate(values:Map<String, String>, position:Position):Void {
		for (name in ["name", "description", "author", "license"]) {
			final value = required(values, name, position);
			if (!PluginPlanRules.safeHeaderValue(value)) {
				Context.error("WordPress.plugin " + name + " is not a safe header value", position);
			}
			if (!PluginPlanRules.printableAscii(value)) {
				Context.error("WordPress.plugin " + name + " must use printable ASCII in the current profile", position);
			}
		}
		if (!PluginPlanRules.validVersion(required(values, "version", position))) {
			Context.error("WordPress.plugin version must be an exact semantic version", position);
		}
		if (!PhpTargetRules.validNamespace(required(values, "namespace", position))) {
			Context.error("WordPress.plugin namespace must be a relative PHP namespace", position);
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
				Context.error("WordPress.plugin collection completed without a definition", position);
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

	static function display(slug:String):String {
		return [for (part in slug.split("-")) upperFirst(part)].join(" ");
	}

	static function upperFirst(value:String):String {
		return value.substr(0, 1).toUpperCase() + value.substr(1);
	}

	static function requiredDefine(name:String, position:Position):String {
		final value = Context.definedValue(name);
		if (value == null || value.length == 0) {
			Context.error("WordPressHx compiler define is missing: " + name, position);
		}
		return value;
	}

	static function required(values:Map<String, String>, name:String, position:Position):String {
		final value = values.get(name);
		if (value == null) {
			Context.error("WordPress.plugin option is missing: " + name, position);
		}
		return value;
	}
	#end
}
