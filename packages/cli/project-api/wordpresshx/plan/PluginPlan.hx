package wordpresshx.plan;

/**
	What `WordPress.plugin` collected at compile time, as the macro writes it
	and `wphx` reads it back (`PluginPlanCodec` defines the JSON once for
	both directions).

	The plan describes WordPress semantics: hooks, REST routes, settings, and
	dynamic block renders. It names no PHP construct, so another emitter can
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

	/** Native `GET` register_rest_route registrations, in declared order. */
	final routes:Array<PluginRoute>;

	final settingsPages:Array<PluginSettingsPage>;

	/** The settings each dynamic block's render function takes after its attributes, one entry per dynamic block of the editor entry. */
	final blockRenders:Array<PluginRenderSettings>;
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
	final parameters:Array<PluginHookParameter>;
	final returnType:PluginHookValue;
	final location:PluginSourceRange;
}

/**
	One required, natively typed parameter of a method that a generated
	adapter calls.

	A parameter of a hook callback, route handler, or render function whose
	name starts with the plugin's option prefix is a setting parameter: the
	adapter passes that setting's stored value instead of a WordPress
	argument.
**/
typedef PluginHookParameter = {
	final name:String;
	final type:PluginHookValue;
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

/** One REST route; this profile admits `GET` routes only. */
typedef PluginRoute = {
	final namespace:String;
	final path:String;
	final permission:PluginRoutePermission;
	final handler:PluginRouteHandler;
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

	/** The route's path values, typed `HookInt` or `HookString`, then the setting parameters, in handler order. */
	final parameters:Array<PluginHookParameter>;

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
	/**
		A string, an integer, or a boolean: `HookString`, `HookInt`, or
		`HookBool`. An enum abstract over `String` or `Int` is sent as its
		underlying value.
	**/
	ResponseValue(type:PluginHookValue);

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

/** One admin page under the WordPress Settings menu, saved through the Settings API. */
typedef PluginSettingsPage = {
	/** The menu slug, which is also the settings group. */
	final slug:String;

	final title:String;
	final menuTitle:String;

	/** The capability WordPress checks before it shows the page and before options.php saves it. */
	final capability:String;

	final settings:Array<PluginSetting>;

	/**
		The markup-package function the page prints between its heading and
		its form, or null. It takes one parameter per setting, named after the
		option, in the order of `settings`, and returns ServerMarkup.
	**/
	final intro:Null<PluginHookCallback>;

	final location:PluginSourceRange;
}

/** One WordPress option registered with register_setting and shown as a field on its settings page. */
typedef PluginSetting = {
	/** The option name for get_option and the form field name. */
	final name:String;

	/** The field label. */
	final label:String;

	/** `HookString` (a text field) or `HookBool` (a checkbox). */
	final type:PluginHookValue;

	/** The typed Haxe method WordPress calls through sanitize_option before it stores a value: `(value:T) -> T`. */
	final sanitize:PluginHookCallback;

	final location:PluginSourceRange;
}

/** The plugin settings that one dynamic block's render function takes after the block's attributes, in order. */
typedef PluginRenderSettings = {
	final block:String;
	final className:String;
	final methodName:String;
	final settings:Array<PluginHookParameter>;
}
