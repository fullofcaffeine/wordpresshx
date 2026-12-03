package wordpresshx;

#if macro
import haxe.Json;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import sys.io.File;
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
	A WordPress action. `Callback` is the complete native argument list that
	WordPress passes to listeners, written as a Haxe function type.
**/
abstract ActionHook<Callback>(String) {
	@:allow(wordpresshx.Hooks) function new(name:String) {
		this = name;
	}
}

/**
	A WordPress filter. The first parameter of `Callback` is the filtered value,
	the remaining parameters are the extra native arguments, and the return
	type is the filtered value type.
**/
abstract FilterHook<Callback>(String) {
	@:allow(wordpresshx.Hooks) function new(name:String) {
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
}

/**
	WordPress's `WP_REST_Server`. It types the `rest_api_init` contract; a Haxe
	callback cannot receive one in this profile.
**/
@:native("WP_REST_Server") extern final class RestServer {}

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
		Only users who have this WordPress capability, checked with
		`current_user_can()`. When the check fails, WordPress answers 401 to
		visitors who are not logged in and 403 to logged-in users. Use a
		capability that needs no object ID, such as `"read"`, `"edit_posts"`, or
		`"manage_options"`; a capability that every user holds, such as
		`"exist"`, makes the route public.
	**/
	Capability(name:String);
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
		A `GET` route (`WP_REST_Server::READABLE`), written as one inline object:

		```haxe
		Rest.get({
			namespace: "todo/v1",
			path: "/todos/(?P<id>\\d+)",
			permission: Permission.Capability("edit_posts"),
			handler: Todos.show
		})
		```

		Each named group of `path` reaches the handler parameter of the same
		name. A parameter is `Int` or `String`; WordPress checks the value
		against that type before the permission and the handler run, and answers
		400 when it does not fit. The handler returns a record of `String`,
		`Int`, and `Bool` fields, which WordPress sends as a JSON object.
	**/
	public static macro function get(route:Expr):ExprOf<RestRoute> {
		return WordPress.collectRoute("GET", route);
	}
}

/** The result of checking one route path against the rules of this profile. */
@:noCompletion enum RestPathCheck {
	/** The named groups, in pattern order. */
	ValidPath(groups:Array<String>);

	/** Why the path is outside this profile, written to follow the word "path". */
	InvalidPath(reason:String);
}

/**
	The `Update URI` rule shared by the compile-time macro and the wphx plan
	reader, so a plan that a project macro rewrote is checked by the same rule.
**/
@:noCompletion final class UpdateUriRules {
	/** The default: WordPress 5.8+ documents `Update URI: false` for a plugin that no update server may update. */
	public static inline final NONE = "false";

	static final URI = ~/^https:\/\/[A-Za-z0-9.-]+(?::[0-9]+)?(?:[\/?#][!-~]*)?$/;

	/**
		An https URI with a host, in printable ASCII without spaces. WordPress
		names the `update_plugins_<host>` filter after the host, and a star
		followed by a slash would end the PHP comment that holds the header.
	**/
	public static function validUri(value:String):Bool {
		// The macro's PCRE `$` also matches before a final newline, so reject one explicitly.
		return value.indexOf("\n") < 0 && value.indexOf("*/") < 0 && URI.match(value);
	}
}

/**
	REST route rules shared by the compile-time macro and the wphx plan reader,
	so a plan that a project macro rewrote is checked by the same rules.
**/
@:noCompletion final class RestRules {
	static final NAMESPACE = ~/^[a-z0-9]+(?:-[a-z0-9]+)*(?:\/[a-z][a-z0-9.-]*)+$/;
	static final IDENTIFIER = ~/^[A-Za-z_][A-Za-z0-9_]*$/;
	static final CAPABILITY = ~/^[a-z][a-z0-9_]*$/;
	static final OPTIONAL_GROUP = "makes a named group optional; every named group must capture whenever the route matches, so do not put it after |, under ?, * or {0, or inside (?!...) or (?<!...)";

	/** Route parameter names that the generated PHP adapter uses for its own variables, or that PHP reserves. */
	public static final RESERVED_PARAMETERS = ["request", "record", "this"];

	/** A lowercase plugin/version prefix without edge slashes, such as `todo/v1`. */
	public static function validNamespace(namespace:String):Bool {
		// The macro's PCRE `$` also matches before a final newline, so reject one explicitly.
		return namespace.indexOf("\n") < 0 && NAMESPACE.match(namespace);
	}

	/** A capability name of lowercase letters, digits, and underscores, such as `edit_posts`. */
	public static function validCapability(name:String):Bool {
		return name.indexOf("\n") < 0 && CAPABILITY.match(name);
	}

	/** The adapter method that checks one capability; capabilities are lowercase, so distinct ones never collide. */
	public static function permissionMethod(capability:String):String {
		return "can_" + capability;
	}

	/**
		The key under which WordPress stores and matches a checked route:
		`'/' . $namespace . '/' . trim( $path, '/' )`, matched with the `i` flag.
		Letters outside escapes are lowercased, so two routes that WordPress
		cannot tell apart get the same key.
	**/
	public static function routeKey(namespace:String, path:String):String {
		final full = "/" + namespace + path;
		final key = new StringBuf();
		var escaped = false;
		for (index in 0...full.length) {
			final character = full.charAt(index);
			key.add(escaped ? character : character.toLowerCase());
			escaped = !escaped && character == "\\";
		}
		return key.toString();
	}

	/**
		Check a route pattern and return its named groups. WordPress matches the
		pattern with `preg_match( '@^' . $route . '$@i', ... )` and passes each
		named group to the route as the parameter of the same name. This admits
		a subset of PCRE in which the groups found here are exactly the groups
		PCRE captures on every match: plain, `(?:...)`, and lookaround groups,
		character classes without POSIX names, and no `\Q...\E`, comments, inline
		flags, or verbs.
	**/
	public static function check(path:String):RestPathCheck {
		if (path.length < 2 || path.length > 240 || !StringTools.startsWith(path, "/")) {
			return InvalidPath("must start with / and hold 2 to 240 characters");
		}
		if (StringTools.startsWith(path, "//") || StringTools.endsWith(path, "/")) {
			return InvalidPath("must not start with // or end with /; WordPress removes those slashes when it registers the route");
		}
		for (index in 0...path.length) {
			final code = path.charCodeAt(index);
			if (code <= 32 || code >= 127) {
				return InvalidPath("must use printable ASCII without spaces");
			}
			if (code == "@".code) {
				return InvalidPath("must not contain @: WordPress uses @ to delimit the route pattern");
			}
		}
		final groups:Array<String> = [];
		// One frame per open group. The first frame is the whole pattern.
		final frames:Array<RestPathFrame> = [new RestPathFrame(false, false)];
		var index = 0;
		var inClass = false;
		while (index < path.length) {
			final character = path.charAt(index);
			final rest = path.substr(index);
			if (character == "\\") {
				if (index + 1 >= path.length) {
					return InvalidPath("must not end with a lone backslash");
				}
				if (rest.charAt(1) == "Q" || rest.charAt(1) == "E") {
					return InvalidPath("must not quote text with \\Q...\\E; escape each character instead");
				}
				index += 2;
				continue;
			}
			if (inClass) {
				if (character == "[" && rest.length > 1 && ":.=".indexOf(rest.charAt(1)) >= 0) {
					return InvalidPath("must not use POSIX classes such as [:alpha:]; list the characters instead");
				}
				if (character == "]") {
					inClass = false;
				}
				index++;
				continue;
			}
			switch character {
				case "[":
					inClass = true;
					index++;
					// A ] right after [ or [^ is a literal member of the class.
					if (path.charAt(index) == "^") {
						index++;
					}
					if (path.charAt(index) == "]") {
						index++;
					}
				case "(":
					if (StringTools.startsWith(rest, "(?P<")) {
						final end = path.indexOf(">", index + 4);
						final name = end < 0 ? "" : path.substring(index + 4, end);
						if (!IDENTIFIER.match(name)) {
							return InvalidPath("group names must be identifiers, as in (?P<id>\\d+)");
						}
						if (groups.indexOf(name) >= 0) {
							return InvalidPath("names the group " + name + " twice");
						}
						groups.push(name);
						frames.push(new RestPathFrame(true, false));
						index = end + 1;
					} else if (StringTools.startsWith(rest, "(?:") || StringTools.startsWith(rest, "(?=")) {
						frames.push(new RestPathFrame(false, false));
						index += 3;
					} else if (StringTools.startsWith(rest, "(?<=")) {
						frames.push(new RestPathFrame(false, false));
						index += 4;
					} else if (StringTools.startsWith(rest, "(?!")) {
						frames.push(new RestPathFrame(false, true));
						index += 3;
					} else if (StringTools.startsWith(rest, "(?<!")) {
						frames.push(new RestPathFrame(false, true));
						index += 4;
					} else if (StringTools.startsWith(rest, "(?") || StringTools.startsWith(rest, "(*")) {
						return InvalidPath("may use only (?P<name>...), (...), (?:...), and lookaround groups");
					} else {
						frames.push(new RestPathFrame(false, false));
						index++;
					}
				case ")":
					final frame = frames.pop();
					if (frame == null || frames.length == 0) {
						return InvalidPath("closes a group that it never opened");
					}
					index++;
					final quantifier = path.substr(index);
					final optional = StringTools.startsWith(quantifier, "?")
						|| StringTools.startsWith(quantifier, "*")
						|| StringTools.startsWith(quantifier, "{0")
						|| StringTools.startsWith(quantifier, "{,");
					final holdsNamed = frame.named || frame.containsNamed;
					if (holdsNamed && (optional || frame.negative)) {
						return InvalidPath(OPTIONAL_GROUP);
					}
					if (frame.alternation && frame.containsNamed) {
						return InvalidPath(OPTIONAL_GROUP);
					}
					if (holdsNamed) {
						frames[frames.length - 1].containsNamed = true;
					}
				case "|":
					frames[frames.length - 1].alternation = true;
					index++;
				case _:
					index++;
			}
		}
		if (inClass) {
			return InvalidPath("leaves a character class open");
		}
		if (frames.length != 1) {
			return InvalidPath("leaves a group open");
		}
		if (frames[0].alternation && frames[0].containsNamed) {
			return InvalidPath(OPTIONAL_GROUP);
		}
		return ValidPath(groups);
	}
}

/** One open group while `RestRules.check` scans a route pattern. */
@:noCompletion private final class RestPathFrame {
	public final named:Bool;
	public final negative:Bool;
	public var containsNamed = false;
	public var alternation = false;

	public function new(named:Bool, negative:Bool) {
		this.named = named;
		this.negative = negative;
	}
}

/**
	The WordPress capability that a settings page requires. WordPress checks it
	before it shows the page.

	`options.php`, which saves every settings page, checks `manage_options`
	unless the `option_page_capability_<group>` filter changes it. Only
	`ManageOptions` is admitted, so the two checks agree; a further constant
	needs that filter, generated beside its page.
**/
enum abstract SettingsCapability(String) to String {
	/** `manage_options`: administrators have it on a single site. */
	final ManageOptions = "manage_options";
}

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

	/**
		The public PHP adapter methods generated for one page, which no hook
		callback may share. The macro and the wphx plan reader both use it.
	**/
	@:noCompletion public static function adapterMethods(slug:String, optionNames:Array<String>):Array<String> {
		final names = ["render_" + slug.split("-").join("_")];
		for (option in optionNames) {
			names.push("field_" + option);
			names.push("sanitize_" + option);
			names.push(Setting.readMethod(option));
		}
		return names;
	}

	/**
		The adapter methods that register every page (on `admin_menu`), every
		setting (on `init`), and every section and field (on `admin_init`);
		present once a plugin has a settings page.
	**/
	@:noCompletion public static function registrationMethods():Array<String> {
		return ["register_settings_pages", "register_settings", "register_settings_fields"];
	}

	/**
		WordPress's own settings groups (`wp-admin/options.php` in WordPress
		7.0). `register_setting` adds an option to an existing group, and
		saving a page saves every option in its group, so a plugin page may
		not use one of these as its slug.
	**/
	@:noCompletion public static function coreGroups():Array<String> {
		return [
			"general",
			"discussion",
			"media",
			"reading",
			"writing",
			"misc",
			"options",
			"privacy"
		];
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

	/**
		The prefix of every option name the plugin owns: its slug written with
		underscores, followed by `_`. A hook callback, route handler, or render
		function parameter whose name starts with it receives that setting.
		The macro and the wphx plan reader both use it.
	**/
	@:noCompletion public static function optionPrefix(pluginSlug:String):String {
		return pluginSlug.split("-").join("_") + "_";
	}

	/**
		The public PHP adapter method that returns an option's stored value as
		its field shows it; every generated reader of the option calls it.
	**/
	@:noCompletion public static function readMethod(optionName:String):String {
		return "setting_" + optionName;
	}
}

#if macro
private typedef SourceLocation = {
	final path:String;
	final startLine:Int;
	final startColumn:Int;
	final endLine:Int;
	final endColumn:Int;
}

private typedef CollectedParameter = {
	final name:String;
	final type:String;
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
	final parameters:Array<CollectedParameter>;
}

private typedef CollectedCallback = {
	final className:String;
	final methodName:String;
	final parameters:Array<CollectedParameter>;
	final returnType:String;
	final location:SourceLocation;

	/** Where the callback is referenced, for diagnostics; not part of the plan. */
	final reference:Position;
}

private typedef CollectedHook = {
	final isFilter:Bool;
	final hook:String;
	final priority:Int;
	final callback:CollectedCallback;
}

private typedef CollectedSetting = {
	final name:String;
	final label:String;
	final type:String;
	final sanitize:CollectedCallback;
	final location:SourceLocation;
	final position:Position;
}

private typedef CollectedSettingsPage = {
	final slug:String;
	final title:String;
	final menuTitle:String;
	final capability:String;
	final settings:Array<CollectedSetting>;

	/** The markup-package function the page prints above its form, if any. */
	final intro:Null<CollectedCallback>;

	final location:SourceLocation;
}

private typedef HookContract = {
	final name:String;
	final isFilter:Bool;
	final arguments:Array<{name:String, t:Type}>;
	final result:Type;
}

/** A resolved public static project method, before hook- or route-specific checks. */
private typedef StaticMethod = {
	final className:String;
	final methodName:String;
	final display:String;
	final arguments:Array<{name:String, opt:Bool, t:Type}>;
	final result:Type;
	final location:SourceLocation;
}

private enum CollectedPermission {
	PublicPermission;
	CapabilityPermission(name:String);
}

private typedef CollectedHandler = {
	final className:String;
	final methodName:String;
	final parameters:Array<CollectedParameter>;
	final response:Array<CollectedParameter>;
	final location:SourceLocation;
}

private typedef CollectedRoute = {
	final method:String;
	final namespace:String;
	final path:String;
	final permission:CollectedPermission;
	final handler:CollectedHandler;
	final handlerPosition:Position;
}

private typedef CollectedOptions = {
	final hooks:Array<CollectedHook>;
	final routes:Array<CollectedRoute>;
	final settingsPages:Array<CollectedSettingsPage>;
}

/**
	The plugin settings that a dynamic block's render function takes after
	the block's attributes, as the stock compile typed its signature.
**/
private typedef CollectedRender = {
	final block:String;
	final className:String;
	final methodName:String;
	final settings:Array<CollectedParameter>;
}

private typedef CollectedPlugin = {
	final slug:String;
	final profile:String;
	final name:String;
	final description:String;
	final version:String;
	final author:String;
	final license:String;
	final updateUri:String;
	final namespace:String;
	final location:SourceLocation;
	final hooks:Array<CollectedHook>;
	final routes:Array<CollectedRoute>;
	final settingsPages:Array<CollectedSettingsPage>;
	final blockRenders:Array<CollectedRender>;
}
#end

/** Haxe-first WordPress declarations collected at compile time. */
final class WordPress {
	#if macro
	static var collected:Null<CollectedPlugin>;
	static var writerRegistered = false;

	static final PHP_SUPERGLOBALS = [
		"GLOBALS",
		"_SERVER",
		"_GET",
		"_POST",
		"_FILES",
		"_COOKIE",
		"_SESSION",
		"_REQUEST",
		"_ENV"
	];

	/** Non-null only while `WordPress.plugin` types its `hooks` entries. */
	static var hookCollection:Null<Array<CollectedHook>>;

	/** Non-null only while `WordPress.plugin` types its `routes` entries. */
	static var routeCollection:Null<Array<CollectedRoute>>;

	/** Non-null only while `WordPress.plugin` types its `settingsPages` entries. */
	static var settingsPageCollection:Null<Array<CollectedSettingsPage>>;

	/** Non-null only while `SettingsPage.options` types its `settings` entries. */
	static var settingCollection:Null<Array<CollectedSetting>>;

	/**
		Every setting of the plugin, collected before its hooks and routes so
		that their callbacks can take settings as parameters.
	**/
	static var declaredSettings:Array<CollectedSetting> = [];

	/** Gutenberg's block name rule, `namespace/slug`. */
	static final BLOCK_NAME = ~/^[a-z][a-z0-9-]*\/[a-z][a-z0-9-]*$/;

	/** Text WordPress prints as HTML (menu titles, field labels) is limited to this alphabet. */
	static final DISPLAY_TEXT = ~/^[A-Za-z0-9 .,:;!?()'_\/-]+$/;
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
		if (!~/^[a-z0-9]+(?:-[a-z0-9]+)*$/.match(slug)) {
			Context.error("WordPress.plugin requires a lowercase portable project slug", position);
		}

		final displayName = display(slug);
		final values = [
			"name" => displayName,
			"description" => displayName + " generated by WordPressHx.",
			"version" => "0.0.0",
			"author" => "WordPressHx project",
			"license" => "GPL-2.0-or-later",
			"updateUri" => UpdateUriRules.NONE,
			"namespace" => phpNamespace(slug)
		];
		declaredSettings = [];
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
			namespace: required(values, "namespace", position),
			location: sourceLocation(position),
			hooks: declared.hooks,
			routes: declared.routes,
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
				var hooks:Null<Array<CollectedHook>> = null;
				var routes:Null<Array<CollectedRoute>> = null;
				var settingsPages:Null<Array<CollectedSettingsPage>> = null;
				// Settings first, wherever they are written: a hook callback or route
				// handler may take a setting as a parameter.
				for (field in fields) {
					if (field.field == "settingsPages") {
						if (settingsPages != null) {
							Context.error("WordPress.plugin settingsPages may be declared once", field.expr.pos);
						}
						settingsPages = collectSettingsPages(field.expr);
						declaredSettings = [for (page in settingsPages) for (setting in page.settings) setting];
					}
				}
				for (field in fields) {
					if (field.field == "settingsPages") {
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
					if (field.field == "updateUri" && !UpdateUriRules.validUri(value)) {
						Context.error("WordPress.plugin updateUri must be an https URI with a host, such as https://updates.example.com/my-plugin/. "
							+ "Leave it out to emit `Update URI: false`, which stops WordPress.org from offering a plugin with the same slug as an update",
							field.expr.pos);
					}
					values.set(field.field, value);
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
			owners.set(hook.callback.methodName.toLowerCase(), qualified(hook.callback));
			positions.set(hook.callback.methodName.toLowerCase(), hook.callback.reference);
		}
		for (route in options.routes) {
			final handler = route.handler.className + "." + route.handler.methodName;
			final handlerName = route.handler.methodName.toLowerCase();
			final handlerOwner = owners.get(handlerName);
			if (handlerOwner != null && handlerOwner != handler) {
				Context.error(handlerOwner
					+ " and REST handler "
					+ handler
					+ " would share one PHP adapter method name; PHP method names are case-insensitive, so rename one of them",
					route.handlerPosition);
			}
			owners.set(handlerName, handler);
			positions.set(handlerName, route.handlerPosition);
		}
		for (route in options.routes) {
			switch route.permission {
				case PublicPermission:
				case CapabilityPermission(capability):
					final method = RestRules.permissionMethod(capability);
					final owner = owners.get(method);
					if (owner != null && owner != method) {
						Context.error(owner + " would share the PHP adapter method name " + method
							+ " with the generated check for Permission.Capability(\"" + capability + "\"); rename " + owner,
							route.handlerPosition);
					}
					owners.set(method, method);
			}
		}
		if (options.settingsPages.length > 0) {
			var generated = SettingsPage.registrationMethods();
			for (page in options.settingsPages) {
				generated = generated.concat(SettingsPage.adapterMethods(page.slug, [for (setting in page.settings) setting.name]));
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
					options.routes[0].handlerPosition);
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
				return fieldContract(field);
			}
		}
		return null;
	}

	/** Type each listed registration in source order; that order is the native registration order. */
	/** Type each listed settings page in source order; that order is the Settings menu order. */
	static function collectSettingsPages(expression:Expr):Array<CollectedSettingsPage> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: Context.error("WordPress.plugin settingsPages must be an inline array of SettingsPage.options calls", expression.pos);
		};
		final pages:Array<CollectedSettingsPage> = [];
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
		if (!whole(~/^[a-z0-9]+(?:-[a-z0-9]+)*$/, slug) || (slug != pluginSlug && !StringTools.startsWith(slug, pluginSlug + "-"))) {
			Context.error("SettingsPage.options slug `"
				+ shown(slug)
				+ "` must be the plugin slug `"
				+ pluginSlug
				+ "` or start with `"
				+ pluginSlug
				+ "-`, in lowercase words joined by hyphens: WordPress asks plugins to prefix the names they own",
				requiredField(seen, "slug").pos);
		}
		if (SettingsPage.coreGroups().indexOf(slug) >= 0) {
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
		final settings = collectSettings(requiredField(seen, "settings"));
		final introExpr = seen.get("intro");
		final intro = introExpr == null ? null : settingsIntro(introExpr, settings);
		for (existing in pages) {
			if (existing.slug == slug) {
				Context.error("Duplicate settings page slug `" + slug + "`: WordPress keeps one admin page and one settings group per slug",
					requiredField(seen, "slug").pos);
			}
			for (setting in settings) {
				for (other in existing.settings) {
					if (other.name == setting.name) {
						Context.error("Duplicate setting `" + setting.name + "`: WordPress stores one option per name", setting.position);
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
	static function settingsIntro(expression:Expr, settings:Array<CollectedSetting>):CollectedCallback {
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
			returnType: "ServerMarkup",
			location: method.location,
			reference: expression.pos
		};
	}

	static function collectSettings(expression:Expr):Array<CollectedSetting> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: Context.error("SettingsPage.options settings must be an inline array of Setting.field calls", expression.pos);
		};
		if (entries.length == 0) {
			Context.error("SettingsPage.options settings must list at least one Setting.field", expression.pos);
		}
		final settings:Array<CollectedSetting> = [];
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
		final prefix = requiredDefine("wordpress-hx-project-id", position).split("-").join("_") + "_";
		if (!whole(~/^[a-z][a-z0-9_]*$/, optionName)
			|| !StringTools.startsWith(optionName, prefix)
			|| optionName.length == prefix.length
			|| optionName.length > 191) {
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
			if (existing.name == optionName) {
				Context.error("Duplicate setting `" + optionName + "`: WordPress stores one option per name", name.pos);
			}
		}
		settings.push({
			name: optionName,
			label: fieldLabel,
			type: callback.returnType,
			sanitize: callback,
			location: sourceLocation(position),
			position: name.pos
		});
		return macro wordpresshx.WordPress.SettingRegistration.collected;
	}

	/** A sanitize callback has the shape `(value:T) -> T`; T is the setting's type. */
	static function settingCallback(expression:Expr, optionName:String):CollectedCallback {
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
		if (PHP_SUPERGLOBALS.indexOf(argument.name) >= 0) {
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
			location: method.location,
			reference: expression.pos
		};
	}

	/** The setting types this profile stores and renders. Typedefs are followed one level at a time, so `Null` is seen before it is unwrapped. */
	static function settingType(type:Type, role:String, position:Position):String {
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
				"String";
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Bool"):
				"Bool";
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
		if (StringTools.trim(value) != value || value.length == 0 || value.length > 100 || !whole(DISPLAY_TEXT, value)) {
			Context.error(label
				+ " is printed by WordPress as HTML; use 1 to 100 letters, digits, spaces, or . , : ; ! ? ( ) ' _ / -, with no leading or trailing space",
				expression.pos);
		}
		return value;
	}

	/**
		True when the pattern matches all of `value`. In the macro interpreter
		`$` also matches before a final newline, so the match must also end
		at the end of the value.
	**/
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

	static function whole(pattern:EReg, value:String):Bool {
		return pattern.match(value) && pattern.matchedPos().pos == 0 && pattern.matchedPos().len == value.length;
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

	static function collectHooks(expression:Expr):Array<CollectedHook> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: Context.error("WordPress.plugin hooks must be an inline array of Hook.action and Hook.filter calls", expression.pos);
		};
		final hooks:Array<CollectedHook> = [];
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
		final contract = hookContract(hook, label);
		if (contract.isFilter != isFilter) {
			Context.error("`"
				+ contract.name
				+ "` is "
				+ (contract.isFilter ? "a filter; register it with Hook.filter" : "an action; register it with Hook.action"),
				hook.pos);
		}
		final resolvedPriority = priority == null || isNullLiteral(priority) ? 10 : constantPriority(priority);
		final registration:CollectedHook = {
			isFilter: isFilter,
			hook: contract.name,
			priority: resolvedPriority,
			callback: staticCallback(callback, contract, label)
		};
		for (existing in hooks) {
			final sameCallback = existing.callback.className == registration.callback.className
				&& existing.callback.methodName == registration.callback.methodName;
			if (sameCallback && existing.hook == registration.hook && existing.priority == registration.priority) {
				Context.error("Duplicate hook registration: " + qualified(registration.callback) + " is already registered on `" + registration.hook
					+ "` at priority " + registration.priority + "; WordPress keeps one entry per callback and priority",
					position);
			}
			if (!sameCallback && existing.callback.methodName.toLowerCase() == registration.callback.methodName.toLowerCase()) {
				Context.error("Hook callbacks "
					+ qualified(existing.callback)
					+ " and "
					+ qualified(registration.callback)
					+ " would share one PHP adapter method name; PHP method names are case-insensitive, so rename one of them",
					callback.pos);
			}
		}
		hooks.push(registration);
		return macro wordpresshx.WordPress.HookRegistration.collected;
	}

	/** Type each listed route in source order; that order is the native registration order. */
	static function collectRoutes(expression:Expr):Array<CollectedRoute> {
		final message = "Each WordPress.plugin routes entry must be exactly one Rest.get call";
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: Context.error("WordPress.plugin routes must be an inline array of Rest.get calls", expression.pos);
		};
		final routes:Array<CollectedRoute> = [];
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

	public static function collectRoute(method:String, route:Expr):Expr {
		final label = "Rest." + method.toLowerCase();
		final position = Context.currentPos();
		final routes = routeCollection;
		if (routes == null) {
			Context.error(label + " must be listed in WordPress.plugin({routes: [...]})", position);
		}
		final fields = switch route.expr {
			case EObjectDecl(fields): fields;
			case _: Context.error(label + " takes one inline object: {namespace, path, permission, handler}", route.pos);
		};
		final values = new Map<String, Expr>();
		for (field in fields) {
			if (["namespace", "path", "permission", "handler"].indexOf(field.field) < 0) {
				Context.error("Unknown " + label + " field " + field.field + "; a route has namespace, path, permission, and handler", field.expr.pos);
			}
			if (values.exists(field.field)) {
				Context.error(label + " field " + field.field + " is declared twice", field.expr.pos);
			}
			values.set(field.field, field.expr);
		}
		final namespaceExpr = values.get("namespace");
		if (namespaceExpr == null) {
			Context.error(label + " needs `namespace`, a plugin/version prefix such as \"todo/v1\"", route.pos);
		}
		final namespace = literalString(namespaceExpr, label + " namespace");
		if (!RestRules.validNamespace(namespace)) {
			Context.error(label
				+ " namespace must be a lowercase plugin/version prefix without edge slashes, such as \"todo/v1\"; WordPress prefixes every route with it",
				namespaceExpr.pos);
		}
		final pathExpr = values.get("path");
		if (pathExpr == null) {
			Context.error(label + " needs `path`, a route pattern such as \"/todos/(?P<id>\\\\d+)\"", route.pos);
		}
		final path = literalString(pathExpr, label + " path");
		final groups = routeGroups(path, label, pathExpr.pos);
		final prefix = optionPrefix(pathExpr.pos);
		for (group in groups) {
			if (StringTools.startsWith(group, prefix)) {
				Context.error(label + " path " + path + " captures " + group + ", but a handler parameter whose name starts with " + prefix
					+ " receives a setting, not a path value; rename the group",
					pathExpr.pos);
			}
		}
		final display = method + " " + namespace + path;
		final permissionExpr = values.get("permission");
		if (permissionExpr == null) {
			Context.error(label
				+ " route "
				+ display
				+
				" must declare `permission`: WordPress requires a permission_callback for every route. Use Permission.Public for a route anyone may call, or Permission.Capability(\"edit_posts\") for users with that capability",
				route.pos);
		}
		final permission = routePermission(permissionExpr, label);
		final handlerExpr = values.get("handler");
		if (handlerExpr == null) {
			Context.error(label + " route " + display + " needs `handler`, a public static method that serves it", route.pos);
		}
		final handler = routeHandler(handlerExpr, label, path, groups);
		final key = RestRules.routeKey(namespace, path);
		for (existing in routes) {
			if (existing.method == method && RestRules.routeKey(existing.namespace, existing.path) == key) {
				Context.error("Duplicate REST route " + display + ": WordPress would call only the handler registered first", position);
			}
		}
		routes.push({
			method: method,
			namespace: namespace,
			path: path,
			permission: permission,
			handler: handler,
			handlerPosition: handlerExpr.pos
		});
		return macro wordpresshx.WordPress.RestRoute.collected;
	}

	static function literalString(expression:Expr, role:String):String {
		return switch expression.expr {
			case EConst(CString(value, _)): value;
			case _: Context.error(role + " must be a literal string", expression.pos);
		};
	}

	static function routeGroups(path:String, label:String, position:Position):Array<String> {
		return switch RestRules.check(path) {
			case ValidPath(groups): groups;
			case InvalidPath(reason): Context.error(label + " path " + reason, position);
		};
	}

	static function routePermission(expression:Expr, label:String):CollectedPermission {
		final message = label + " permission must be written in place as Permission.Public or Permission.Capability(\"<capability>\")";
		final typed = Context.typeExpr({expr: ECheckType(expression, macro :wordpresshx.WordPress.Permission), pos: expression.pos});
		return switch unwrap(typed).expr {
			case TField(_, FEnum(owner, field)) if (isApiType(owner.get().module, owner.get().name, "Permission")
				&& field.name == "Public"):
				PublicPermission;
			case TCall({expr: TField(_, FEnum(owner, field))}, [argument])
				if (isApiType(owner.get().module, owner.get().name, "Permission") && field.name == "Capability"):
				switch unwrap(argument).expr {
					case TConst(TString(name)):
						if (!RestRules.validCapability(name)) {
							Context.error("Permission.Capability needs a WordPress capability name of lowercase letters, digits, and underscores, such as \"edit_posts\"",
								argument.pos);
						}
						CapabilityPermission(name);
					case _:
						Context.error("Permission.Capability needs a literal capability name, such as \"edit_posts\"", argument.pos);
				}
			case _:
				Context.error(message, expression.pos);
		};
	}

	static function routeHandler(expression:Expr, label:String, path:String, groups:Array<String>):CollectedHandler {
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
		final parameters:Array<CollectedParameter> = [];
		for (argument in method.arguments.slice(0, pathArguments)) {
			if (argument.opt) {
				Context.error(role
					+ " parameter "
					+ argument.name
					+ " must be required; WordPress passes every named group of the route path", expression.pos);
			}
			if (PHP_SUPERGLOBALS.indexOf(argument.name) >= 0) {
				Context.error(role + " parameter " + argument.name + " has the name of a PHP superglobal; rename it and its route group", expression.pos);
			}
			if (RestRules.RESERVED_PARAMETERS.indexOf(argument.name) >= 0) {
				Context.error(role + " parameter " + argument.name + " is a variable of the generated PHP adapter; rename it and its route group",
					expression.pos);
			}
			final type = pathParameterType(argument.t, role + " parameter " + argument.name, expression.pos);
			if (groups.indexOf(argument.name) < 0) {
				Context.error(role + " parameter " + argument.name + " has no named group (?P<" + argument.name + ">...) in the route path " + path,
					expression.pos);
			}
			parameters.push({name: argument.name, type: type});
		}
		for (group in groups) {
			if (!Lambda.exists(parameters, parameter -> parameter.name == group)) {
				Context.error("Route path " + path + " captures " + group + ", but " + role + " has no parameter named " + group, expression.pos);
			}
		}
		return {
			className: method.className,
			methodName: method.methodName,
			parameters: parameters.concat(settingArguments(method.arguments.slice(pathArguments), role, expression.pos)),
			response: responseFields(method.result, role, expression.pos),
			location: method.location
		};
	}

	/** A route path carries text, so a handler parameter is a non-null `Int` or `String`. */
	static function pathParameterType(type:Type, role:String, position:Position):String {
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
				"String";
			case TAbstract(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "Int"):
				"Int";
			case _:
				Context.error(role + " has type " + TypeTools.toString(type) + ", which a route path cannot carry in this profile; use Int or String",
					position);
		};
	}

	/**
		The fields of the record a route handler returns, in declaration order.
		WordPress encodes the generated PHP array as a JSON object.
	**/
	static function responseFields(result:Type, role:String, position:Position):Array<CollectedParameter> {
		final unencodable = role
			+ " returns "
			+ TypeTools.toString(result)
			+ ", which has no JSON encoding in this profile; return a record (an anonymous structure, usually a typedef) whose fields are String, Int, or Bool";
		final fields = switch result {
			case TAbstract(reference, _) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
				Context.error(role + " return must not be nullable in this profile", position);
			case TMono(reference) if (reference.get() == null):
				Context.error(role + " return type is not known yet; annotate it", position);
			case TMono(reference):
				return responseFields(reference.get(), role, position);
			case TLazy(resolve):
				return responseFields(resolve(), role, position);
			case TType(_, _):
				return responseFields(Context.follow(result, true), role, position);
			case TAnonymous(anonymous):
				anonymous.get().fields.copy();
			case _:
				Context.error(unencodable, position);
		};
		if (fields.length == 0) {
			Context.error(role + " returns a record without fields; WordPress would send an empty PHP array as [] instead of an object", position);
		}
		fields.sort((left, right) -> {
			final leftInfo = Context.getPosInfos(left.pos);
			final rightInfo = Context.getPosInfos(right.pos);
			return leftInfo.file != rightInfo.file ? (leftInfo.file < rightInfo.file ? -1 : 1) : leftInfo.min - rightInfo.min;
		});
		final response:Array<CollectedParameter> = [];
		for (field in fields) {
			final fieldRole = role + " response field " + field.name;
			if (field.meta.has(":optional")) {
				Context.error(fieldRole + " must not be optional", position);
			}
			switch field.kind {
				case FVar(AccNormal, _):
				case _:
					Context.error(fieldRole + " must be a plain field, not a property or method", position);
			}
			response.push({name: field.name, type: nativeType(field.type, fieldRole, position)});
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
				final lowered = methodName.toLowerCase();
				if (lowered == "registerrestroutes" || lowered == "registerblocks" || StringTools.startsWith(methodName, "__")) {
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

	static function hookContract(expression:Expr, label:String):HookContract {
		final typed = Context.typeExpr(expression);
		final field = switch unwrap(typed).expr {
			case TField(_, FStatic(owner, field)) if (isApiType(owner.get().module, owner.get().name, "Hooks")):
				field.get();
			case _:
				Context.error(label + " requires a reviewed hook reference from wordpresshx.WordPress.Hooks, such as Hooks.theTitle", expression.pos);
		};
		final contract = fieldContract(field);
		if (contract == null) {
			Context.error("Hook reference " + field.name + " is not an ActionHook or FilterHook", expression.pos);
		}
		return contract;
	}

	/** The contract one `Hooks` field declares, or null for a field that is not a hook reference. */
	static function fieldContract(field:ClassField):Null<HookContract> {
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
		final name = switch initializer {
			case null: Context.error("Hook reference " + field.name + " is not typed yet", field.pos);
			case {expr: TCall(_, [{expr: TConst(TString(value))}])}: value;
			case _: Context.error("Hook reference " + field.name + " has no literal WordPress hook name", field.pos);
		};
		return switch Context.follow(reference.callbackType) {
			case TFun(arguments, result): {
					name: name,
					isFilter: isFilter,
					arguments: [for (argument in arguments) {name: argument.name, t: argument.t}],
					result: result
				};
			case _: Context.error("Hook reference " + field.name + " has no function contract", field.pos);
		};
	}

	/** Expand every `Hooks` contract into a data row with native type names. */
	public static function contractRows():Expr {
		final hooks = switch Context.getType("wordpresshx.WordPress.Hooks") {
			case TInst(reference, _): reference.get();
			case _: Context.error("wordpresshx.WordPress.Hooks is not a class", Context.currentPos());
		};
		final rows:Array<Expr> = [];
		for (field in hooks.statics.get()) {
			final contract = fieldContract(field);
			if (contract == null) {
				continue;
			}
			final role = "Hook contract " + contract.name;
			final parameters = [
				for (argument in contract.arguments)
					macro $v{contractType(argument.t, role + " argument " + argument.name, field.pos)}
			];
			final result = contract.isFilter ? nativeType(contract.result, role + " result", field.pos) : "Void";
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

	static function staticCallback(expression:Expr, contract:HookContract, label:String):CollectedCallback {
		final method = staticMethod(expression, label + " callback");
		return {
			className: method.className,
			methodName: method.methodName,
			parameters: checkParameters(method.arguments, contract, label, method.display, expression.pos),
			returnType: checkResult(method.result, contract, label, method.display, expression.pos, inMarkupPackage(method.className)),
			location: method.location,
			reference: expression.pos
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
		final hooks = plannedMarkupFunctions("wordpress-hx-markup-callbacks", null, _ -> HookCaller);
		final renders = plannedMarkupFunctions("wordpress-hx-block-renders", BLOCK_NAME, block -> BlockCaller(block));
		final intros = plannedMarkupFunctions("wordpress-hx-settings-intros", ~/^[a-z0-9]+(?:-[a-z0-9]+)*$/, slug -> SettingsPageCaller(slug));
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
		The settings each dynamic block's render function takes after the
		block's attributes. `wphx` types the editor entry before this stock
		compile and lists its render functions in `wordpress-hx-block-renders`,
		in the format checkMarkupCallbacks reads; this compile sees their
		signatures (markupLane). Only the settings are decided here: the
		reflaxe.php compile checks the whole signature against the attributes
		and the settings this records. A render function this compile cannot
		find is recorded without settings and left to that check.
	**/
	static function collectBlockRenders(position:Position):Array<CollectedRender> {
		final renders:Array<CollectedRender> = [];
		for (planned in plannedMarkupFunctions("wordpress-hx-block-renders", BLOCK_NAME, block -> BlockCaller(block))) {
			final block = switch planned.caller {
				case BlockCaller(name): name;
				case HookCaller | SettingsPageCaller(_): Context.error("wordpress-hx-block-renders lists a function that is not a render function", position);
			};
			final field = staticField(planned.className, planned.methodName);
			final arguments = switch field == null ? null : Context.follow(field.type) {
				case TFun(values, _): values;
				case _: [];
			};
			var settings:Array<CollectedParameter> = [];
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

	/** The entries of one define; `key` matches the `<key>=` prefix that the define's entries need, or is null when they have none. */
	static function plannedMarkupFunctions(define:String, key:Null<EReg>, caller:String->MarkupCaller):Array<PlannedMarkupFunction> {
		final value = Context.definedValue(define);
		if (value == null || value.length == 0) {
			return [];
		}
		final pattern = ~/^(?:([a-z0-9][a-z0-9\/-]*)=)?([A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*)\.([A-Za-z_][A-Za-z0-9_]*)\(((?:[A-Za-z_][A-Za-z0-9_]*:(?:String|Int|Bool)(?:,[A-Za-z_][A-Za-z0-9_]*:(?:String|Int|Bool))*)?)\)$/;
		return [
			for (entry in value.split(";")) {
				final matched = pattern.match(entry);
				final prefix = matched ? pattern.matched(1) : null;
				if (!matched || (prefix != null) != (key != null) || (key != null && !key.match(prefix))) {
					Context.fatalError(define + " has an invalid entry: " + entry, Context.currentPos());
				}
				final listed = pattern.matched(4);
				final parameters:Array<CollectedParameter> = [];
				if (listed.length > 0) {
					for (parameter in listed.split(",")) {
						final parts = parameter.split(":");
						parameters.push({name: parts[0], type: parts[1]});
					}
				}
				{
					caller: caller(prefix),
					className: pattern.matched(2),
					methodName: pattern.matched(3),
					parameters: parameters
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
			if (PHP_SUPERGLOBALS.indexOf(parameter.name) >= 0) {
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
		by name and by type. A rewritten plan that renames a WordPress argument
		to a setting, or swaps two settings of one type, fails here at the
		method. `wordpress-hx-private-callbacks` lists them as
		`<class>.<method>(<name>:<type>,...)`, separated by `;`.
	**/
	public static function checkPrivateCallbacks():Void {
		final planned = plannedMarkupFunctions("wordpress-hx-private-callbacks", null, _ -> HookCaller);
		if (planned.length == 0) {
			return;
		}
		Context.onAfterTyping(types -> {
			for (entry in planned) {
				checkPrivateCallback(entry, types);
			}
		});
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

	static function markupParameterType(type:Type):Null<String> {
		return switch Context.follow(type) {
			case TInst(reference, []) if (reference.get().pack.length == 0 && reference.get().name == "String"): "String";
			case TAbstract(reference, []) if (reference.get().pack.length == 0
				&& (reference.get().name == "Int" || reference.get().name == "Bool")):
				reference.get().name;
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
		final used:Null<{pack:Array<String>, name:String}> = switch expression.expr {
			case TField(_, FStatic(reference, _) | FInstance(reference, _, _)) | TNew(reference, _, _) | TTypeExpr(TClassDecl(reference)):
				reference.get();
			case TField(_, FClosure(closure, _)) if (closure != null):
				closure.c.get();
			case TField(_, FEnum(reference, _)) | TTypeExpr(TEnumDecl(reference)):
				reference.get();
			case TTypeExpr(TAbstract(reference)):
				reference.get();
			case _:
				null;
		};
		if (used != null && inMarkup(pack, used.pack, used.name)) {
			rejectMarkup(pack, ownerPath, used.pack.concat([used.name]).join("."), expression.pos);
		}
		TypedExprTools.iter(expression, inner -> rejectMarkupUse(pack, ownerPath, inner));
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
		final portable = portablePath(path);
		for (root in roots) {
			if (root.length > 0 && StringTools.startsWith(portable, root + "/")) {
				return true;
			}
		}
		return false;
	}

	/** Callbacks must live in a project source root, where the wphx build compiles and packages them. */
	static function requireProjectSource(path:String, subject:String, position:Position):Void {
		final roots = requiredDefine("wordpress-hx-source-roots", position).split(",");
		final portable = portablePath(path);
		for (root in roots) {
			if (root.length > 0 && StringTools.startsWith(portable, root + "/")) {
				return;
			}
		}
		Context.error(subject + " must be declared in a project source root (" + roots.join(", ") + ")", position);
	}

	/** A hook callback takes a prefix of the hook's arguments, then the settings it reads (settingArguments). */
	static function checkParameters(arguments:Array<{name:String, opt:Bool, t:Type}>, contract:HookContract, label:String, display:String,
			position:Position):Array<CollectedParameter> {
		final role = label + " callback " + display;
		final hookArguments = leadingArguments(arguments, role, "the hook's own arguments", position);
		if (hookArguments > contract.arguments.length) {
			Context.error(role + " accepts " + count(hookArguments, "argument") + ", but WordPress passes at most "
				+ count(contract.arguments.length, "argument") + " to `" + contract.name + "` " + contractSignature(contract),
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
		final parameters:Array<CollectedParameter> = [];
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
			if (PHP_SUPERGLOBALS.indexOf(argument.name) >= 0) {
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
		return parameters.concat(settingArguments(arguments.slice(hookArguments), role, position));
	}

	/**
		`<plugin slug with underscores>_`, the prefix of every option the
		plugin owns. A hook callback, route handler, or render function
		parameter whose name starts with it receives that setting.
	**/
	static function optionPrefix(position:Position):String {
		return Setting.optionPrefix(requiredDefine("wordpress-hx-project-id", position));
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
	static function settingArguments(arguments:Array<{name:String, opt:Bool, t:Type}>, role:String, position:Position):Array<CollectedParameter> {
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
						+ (setting.type == "Bool" ? "a checkbox (Bool)" : "a text field (String)")
						+ ", but it is declared "
						+ TypeTools.toString(argument.t),
						position);
				}
				{name: argument.name, type: setting.type};
			}
		];
	}

	static function checkResult(result:Type, contract:HookContract, label:String, display:String, position:Position, markupLane:Bool):String {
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
			return "Void";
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
			return "ServerMarkup";
		}
		final type = nativeType(result, label + " callback " + display + " return", position);
		if (!Context.unify(result, contract.result)) {
			Context.error(label + " callback " + display + " returns " + type + ", but `" + contract.name + "` filters a " + expected + " value", position);
		}
		return type;
	}

	/** The closed Haxe value types the generated public PHP adapter can declare natively. */
	static function nativeType(type:Type, role:String, position:Position):String {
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
				"String";
			case TAbstract(reference, []) if (reference.get().pack.length == 0
				&& (reference.get().name == "Int" || reference.get().name == "Bool")):
				reference.get().name;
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

	static function qualified(callback:CollectedCallback):String {
		return callback.className + "." + callback.methodName;
	}

	static function validate(values:Map<String, String>, position:Position):Void {
		for (name in ["name", "description", "author", "license"]) {
			printableHeader(required(values, name, position), name, position);
		}
		final version = required(values, "version", position);
		if (!~/^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?$/.match(version)) {
			Context.error("WordPress.plugin version must be an exact semantic version", position);
		}
		final namespace = required(values, "namespace", position);
		if (!~/^[A-Z_][A-Za-z0-9_]*(?:\\[A-Z_][A-Za-z0-9_]*)*$/.match(namespace)) {
			Context.error("WordPress.plugin namespace must be a relative PHP namespace", position);
		}
	}

	static function printableHeader(value:String, label:String, position:Position):Void {
		if (StringTools.trim(value) != value || value.length == 0 || value.indexOf("*/") >= 0) {
			Context.error("WordPress.plugin " + label + " is not a safe header value", position);
		}
		for (index in 0...value.length) {
			final code = value.charCodeAt(index);
			if (code < 0x20 || code > 0x7e) {
				Context.error("WordPress.plugin " + label + " must use printable ASCII in the current profile", position);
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
				Context.error("WordPress.plugin collection completed without a definition", position);
			}
			final output = requiredDefine("wordpress-hx-plan-output", position);
			File.saveContent(output, encode(plugin) + "\n");
		});
	}

	static function encode(plugin:CollectedPlugin):String {
		return "{"
			+ '"author":'
			+ Json.stringify(plugin.author)
			+ ',"blockRenders":['
			+ [for (render in plugin.blockRenders) encodeRender(render)].join(",")
				+ '],"description":'
				+ Json.stringify(plugin.description)
				+ ',"endColumn":'
				+ plugin.location.endColumn
				+ ',"endLine":'
				+ plugin.location.endLine
				+ ',"hooks":['
				+ [for (hook in plugin.hooks) encodeHook(hook)].join(",")
					+ '],"kind":"plugin"'
					+ ',"license":'
					+ Json.stringify(plugin.license)
					+ ',"name":'
					+ Json.stringify(plugin.name)
					+ ',"namespace":'
					+ Json.stringify(plugin.namespace)
					+ ',"profile":'
					+ Json.stringify(plugin.profile)
					+ ',"routes":['
					+ [for (route in plugin.routes) encodeRoute(route)].join(",")
						+ '],"schema":"wordpress-hx.plugin-plan.v7"'
						+ ',"settingsPages":['
						+ [for (page in plugin.settingsPages) encodeSettingsPage(page)].join(",")
							+ '],"slug":'
							+ Json.stringify(plugin.slug)
							+ ',"sourcePath":'
							+ Json.stringify(portablePath(plugin.location.path))
							+ ',"startColumn":'
							+ plugin.location.startColumn
							+ ',"startLine":'
							+ plugin.location.startLine
							+ ',"updateUri":'
							+ Json.stringify(plugin.updateUri)
							+ ',"version":'
							+ Json.stringify(plugin.version)
							+ "}";
	}

	static function encodeHook(hook:CollectedHook):String {
		final callback = hook.callback;
		final parameters = [
			for (parameter in callback.parameters)
				'{"name":'
				+ Json.stringify(parameter.name)
				+ ',"type":'
				+ Json.stringify(parameter.type)
				+ "}"];
		return '{"callback":{"className":' + Json.stringify(callback.className) + ',"endColumn":' + callback.location.endColumn + ',"endLine":'
			+ callback.location.endLine + ',"methodName":' + Json.stringify(callback.methodName) + ',"parameters":[' + parameters.join(",")
			+ '],"returnType":' + Json.stringify(callback.returnType) + ',"sourcePath":' + Json.stringify(portablePath(callback.location.path))
			+ ',"startColumn":' + callback.location.startColumn + ',"startLine":' + callback.location.startLine + '},"hook":' + Json.stringify(hook.hook)
			+ ',"kind":' + Json.stringify(hook.isFilter ? "filter" : "action") + ',"priority":' + hook.priority + "}";
	}

	static function encodeRender(render:CollectedRender):String {
		return '{"block":' + Json.stringify(render.block) + ',"className":' + Json.stringify(render.className) + ',"methodName":'
			+ Json.stringify(render.methodName) + ',"settings":' + encodeParameters(render.settings) + "}";
	}

	static function encodeRoute(route:CollectedRoute):String {
		final handler = route.handler;
		final permission = switch route.permission {
			case PublicPermission: '{"kind":"public"}';
			case CapabilityPermission(name): '{"capability":' + Json.stringify(name) + ',"kind":"capability"}';
		};
		return '{"handler":{"className":' + Json.stringify(handler.className) + ',"endColumn":' + handler.location.endColumn + ',"endLine":'
			+ handler.location.endLine + ',"methodName":' + Json.stringify(handler.methodName) + ',"parameters":' + encodeParameters(handler.parameters)
			+ ',"response":' + encodeParameters(handler.response) + ',"sourcePath":' + Json.stringify(portablePath(handler.location.path))
			+ ',"startColumn":' + handler.location.startColumn + ',"startLine":' + handler.location.startLine + '},"method":' + Json.stringify(route.method)
			+ ',"namespace":' + Json.stringify(route.namespace) + ',"path":' + Json.stringify(route.path) + ',"permission":' + permission + "}";
	}

	static function encodeParameters(parameters:Array<CollectedParameter>):String {
		return "[" + [
			for (parameter in parameters)
				'{"name":' + Json.stringify(parameter.name) + ',"type":' + Json.stringify(parameter.type) + "}"
		].join(",") + "]";
	}

	static function encodeCallback(callback:CollectedCallback):String {
		final parameters = [
			for (parameter in callback.parameters)
				'{"name":'
				+ Json.stringify(parameter.name)
				+ ',"type":'
				+ Json.stringify(parameter.type)
				+ "}"];
		return '{"className":' + Json.stringify(callback.className) + ',"endColumn":' + callback.location.endColumn + ',"endLine":'
			+ callback.location.endLine + ',"methodName":' + Json.stringify(callback.methodName) + ',"parameters":[' + parameters.join(",")
			+ '],"returnType":' + Json.stringify(callback.returnType) + ',"sourcePath":' + Json.stringify(portablePath(callback.location.path))
			+ ',"startColumn":' + callback.location.startColumn + ',"startLine":' + callback.location.startLine + "}";
	}

	static function encodeSettingsPage(page:CollectedSettingsPage):String {
		final intro = page.intro;
		return '{"capability":'
			+ Json.stringify(page.capability)
			+ encodeLocation(page.location)
			+ ',"intro":'
			+ (intro == null ? "null" : encodeCallback(intro))
			+ ',"menuTitle":'
			+ Json.stringify(page.menuTitle)
			+ ',"settings":['
			+ [for (setting in page.settings) encodeSetting(setting)].join(",")
				+ '],"slug":'
				+ Json.stringify(page.slug)
				+ ',"title":'
				+ Json.stringify(page.title)
				+ "}";
	}

	static function encodeSetting(setting:CollectedSetting):String {
		return '{"label":' + Json.stringify(setting.label) + encodeLocation(setting.location) + ',"name":' + Json.stringify(setting.name) + ',"sanitize":'
			+ encodeCallback(setting.sanitize) + ',"type":' + Json.stringify(setting.type) + "}";
	}

	/** The five source location fields, each preceded by a comma. */
	static function encodeLocation(location:SourceLocation):String {
		return ',"endColumn":' + location.endColumn + ',"endLine":' + location.endLine + ',"sourcePath":' + Json.stringify(portablePath(location.path))
			+ ',"startColumn":' + location.startColumn + ',"startLine":' + location.startLine;
	}

	static function portablePath(path:String):String {
		return path.split("\\").join("/");
	}

	static function sourceLocation(position:Position):SourceLocation {
		final info = Context.getPosInfos(position);
		final source = File.getContent(info.file);
		final start = lineColumn(source, info.min);
		final end = lineColumn(source, info.max);
		return {
			path: info.file,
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

	static function phpNamespace(slug:String):String {
		return [for (part in slug.split("-")) phpSegment(part)].join("\\");
	}

	static function phpSegment(value:String):String {
		final prefixed = value.charCodeAt(0) >= 48 && value.charCodeAt(0) <= 57 ? "P" + value : value;
		return upperFirst(prefixed);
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
