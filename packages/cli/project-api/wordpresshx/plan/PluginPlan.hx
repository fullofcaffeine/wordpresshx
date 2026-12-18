package wordpresshx.plan;

/**
	What `WordPress.plugin` collected at compile time, as the macro writes it
	and `wphx` reads it back (`PluginPlanCodec` defines the JSON once for
	both directions).

	The plan describes WordPress semantics: hooks, REST routes, settings, and
	blocks. It names no PHP construct, so another emitter can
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
	(`HookString`, `HookInt`, or `HookBool`). A filter's first argument is the
	filtered value, so its callbacks return that type; an action's callbacks
	return `HookVoid`.
**/
typedef PluginHookContract = {
	final kind:PluginHookKind;
	final hookName:String;
	final parameters:Array<PluginHookParameter>;
}

/** One native add_action/add_filter registration. */
typedef PluginHook = {
	final kind:PluginHookKind;
	final hookName:String;
	final priority:Int;
	final callback:PluginHookCallback;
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

	/**
		`ServerMarkup` returned by a callback of the markup package, which
		reflaxe.php compiled with server HXX. WordPress receives it as the
		already escaped string. Never a parameter type: a caller can pass any
		string.
	**/
	final HookMarkup = "ServerMarkup";

	/** Every value, in declaration order. */
	public static final ALL:Array<PluginHookValue> = [HookString, HookInt, HookBool, HookVoid, HookMarkup];
}

/** One REST route: the HTTP method it serves, its path, who may call it, and the method that serves it. */
typedef PluginRoute = {
	final method:PluginRouteMethod;
	final namespace:String;
	final path:String;
	final permission:PluginRoutePermission;
	final handler:PluginRouteHandler;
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
		The fields of the JSON body record that the handler takes as its
		parameter `body`, after its path values, in declaration order; null
		when it takes no body. Only a route that is not `GET` has one.
	**/
	final body:Null<Array<PluginBodyField>>;

	/** The settings objects the handler takes after its path values and its body, in order. */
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
		path such as `todo.lab.editor.TodoStore.store`.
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

	/** The name of its parameter that takes the block's attributes record first, or null when it takes none; always null for an intro's loader. */
	final attributesName:Null<String>;

	/** The settings objects it takes after the attributes record, in order. */
	final settings:Array<PluginSettingsParameter>;

	/**
		What it returns, which `PluginPlanRules.markupValue` admits: a
		record of String, Int, Bool, and enum fields, or an Array of such
		records.
	**/
	final result:PluginResponse;

	/** The name of the markup function's parameter that receives the result. */
	final parameter:String;

	final location:PluginSourceRange;
}
