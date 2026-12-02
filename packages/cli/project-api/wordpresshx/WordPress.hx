package wordpresshx;

#if macro
import haxe.Json;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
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
		Native WordPress actions and filters, registered in this order. Each
		entry is one `Hook.action` or `Hook.filter` call.
	**/
	@:optional final hooks:Array<HookRegistration>;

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

/** One reviewed hook contract with native type names (`String`, `Int`, `Bool`, `Void`). */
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
	A WordPress capability that a settings page requires. WordPress checks it
	before it shows the page.

	`options.php`, which saves every settings page, checks `manage_options`
	unless the `option_page_capability_<group>` filter changes it. Only
	`ManageOptions` is admitted, so the two checks agree; a further constant
	needs that filter, generated beside its page.
**/
enum abstract Capability(String) to String {
	/** `manage_options`: administrators have it on a single site. */
	final ManageOptions = "manage_options";
}

/** The fields of one `SettingsPage.options` call. All are required. */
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
	final capability:Capability;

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
**/
final class Setting {
	public static macro function field(name:ExprOf<String>, label:ExprOf<String>, sanitize:Expr):ExprOf<SettingRegistration> {
		return WordPress.collectSetting(name, label, sanitize);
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

private typedef CollectedCallback = {
	final className:String;
	final methodName:String;
	final parameters:Array<CollectedParameter>;
	final returnType:String;
	final location:SourceLocation;

	/** Where the callback is referenced, for diagnostics; not part of the plan. */
	final reference:Position;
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
	final location:SourceLocation;
}

private typedef CollectedHook = {
	final isFilter:Bool;
	final hook:String;
	final priority:Int;
	final callback:CollectedCallback;
}

private typedef HookContract = {
	final name:String;
	final isFilter:Bool;
	final arguments:Array<{name:String, t:Type}>;
	final result:Type;
}

private typedef CollectedPlugin = {
	final slug:String;
	final profile:String;
	final name:String;
	final description:String;
	final version:String;
	final author:String;
	final license:String;
	final namespace:String;
	final location:SourceLocation;
	final hooks:Array<CollectedHook>;
	final settingsPages:Array<CollectedSettingsPage>;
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

	/** Non-null only while `WordPress.plugin` types its `settingsPages` entries. */
	static var settingsPageCollection:Null<Array<CollectedSettingsPage>>;

	/** Non-null only while `SettingsPage.options` types its `settings` entries. */
	static var settingCollection:Null<Array<CollectedSetting>>;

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
			"namespace" => phpNamespace(slug)
		];
		final behavior = options == null ? {hooks: [], settingsPages: []} : readOptions(options, values);
		validate(values, position);
		checkAdapterNames(behavior.hooks, behavior.settingsPages);
		collected = {
			slug: slug,
			profile: profile,
			name: required(values, "name", position),
			description: required(values, "description", position),
			version: required(values, "version", position),
			author: required(values, "author", position),
			license: required(values, "license", position),
			namespace: required(values, "namespace", position),
			location: sourceLocation(position),
			hooks: behavior.hooks,
			settingsPages: behavior.settingsPages
		};
		registerWriter(position);
		return macro({target: wordpresshx.WordPress.WordPressTarget.Plugin} : wordpresshx.WordPress.PluginDefinition);
	}

	#if macro
	static function readOptions(options:ExprOf<PluginOptions>,
			values:Map<String, String>):{hooks:Array<CollectedHook>, settingsPages:Array<CollectedSettingsPage>} {
		return switch options.expr {
			case EObjectDecl(fields):
				var hooks:Null<Array<CollectedHook>> = null;
				var settingsPages:Null<Array<CollectedSettingsPage>> = null;
				for (field in fields) {
					if (field.field == "hooks") {
						if (hooks != null) {
							Context.error("WordPress.plugin hooks may be declared once", field.expr.pos);
						}
						hooks = collectHooks(field.expr);
						continue;
					}
					if (field.field == "settingsPages") {
						if (settingsPages != null) {
							Context.error("WordPress.plugin settingsPages may be declared once", field.expr.pos);
						}
						settingsPages = collectSettingsPages(field.expr);
						continue;
					}
					if (!values.exists(field.field)) {
						Context.error("Unknown WordPress.plugin option " + field.field, field.expr.pos);
					}
					final value = switch field.expr.expr {
						case EConst(CString(source, _)): source;
						case _: Context.error("WordPress.plugin options must be literal strings", field.expr.pos);
					};
					values.set(field.field, value);
				}
				{hooks: hooks == null ? [] : hooks, settingsPages: settingsPages == null ? [] : settingsPages};
			case EConst(CIdent("null")):
				{hooks: [], settingsPages: []};
			case _:
				Context.error("WordPress.plugin options must be an inline typed object", options.pos);
		};
	}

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
			case _: Context.error("SettingsPage.options takes an inline object with slug, title, menuTitle, capability, and settings", page.pos);
		};
		final known = ["slug", "title", "menuTitle", "capability", "settings"];
		final seen = new Map<String, Expr>();
		for (field in fields) {
			if (known.indexOf(field.field) < 0) {
				Context.error("Unknown SettingsPage.options field " + field.field, field.expr.pos);
			}
			if (seen.exists(field.field)) {
				Context.error("SettingsPage.options field " + field.field + " may be declared once", field.expr.pos);
			}
			seen.set(field.field, field.expr);
		}
		final capabilityExpr = seen.get("capability");
		if (capabilityExpr == null) {
			Context.error("SettingsPage.options requires capability: the WordPress capability a user needs to open the page and save it, such as Capability.ManageOptions",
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
			location: sourceLocation(position)
		});
		return macro wordpresshx.WordPress.SettingsPageRegistration.collected;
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
		final reference = staticMethod(expression, label);
		final display = reference.className + "." + reference.field.name;
		final signature = switch Context.follow(reference.field.type) {
			case TFun(arguments, result): {arguments: arguments, result: result};
			case _: Context.error(label + " callback must be a statically typed function", expression.pos);
		};
		if (signature.arguments.length != 1) {
			Context.error(label
				+ " callback "
				+ display
				+ " must accept exactly one parameter, the submitted value, and return the value to store",
				expression.pos);
		}
		final argument = signature.arguments[0];
		if (argument.opt) {
			Context.error(label + " callback " + display + " parameter " + argument.name + " must be required", expression.pos);
		}
		if (PHP_SUPERGLOBALS.indexOf(argument.name) >= 0) {
			Context.error(label
				+ " callback "
				+ display
				+ " parameter "
				+ argument.name
				+ " has the name of a PHP superglobal, which PHP does not allow as a parameter; rename it",
				expression.pos);
		}
		final type = settingType(argument.t, "Setting `" + optionName + "` (from " + display + ")", expression.pos);
		final result = settingType(signature.result, "Setting `" + optionName + "` (from the return of " + display + ")", expression.pos);
		if (type != result) {
			Context.error(label
				+ " callback "
				+ display
				+ " accepts "
				+ type
				+ " but returns "
				+ result
				+ "; it must return the "
				+ type
				+ " value to store",
				expression.pos);
		}
		return {
			className: reference.className,
			methodName: reference.field.name,
			parameters: [{name: argument.name, type: type}],
			returnType: result,
			location: reference.location,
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
				Context.error("SettingsPage.options capability must be a Capability constant, such as Capability.ManageOptions, not a string: only reviewed capabilities are admitted",
					expression.pos);
			case _:
		}
		final typed = Context.typeExpr({expr: ECheckType(expression, macro :wordpresshx.WordPress.Capability), pos: expression.pos});
		final value = constantString(typed);
		if (value == null) {
			Context.error("SettingsPage.options capability must be a Capability constant, such as Capability.ManageOptions", expression.pos);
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
		A hook callback's adapter method has the callback's name; it must not
		share a name with an adapter method generated for a settings page.
	**/
	static function checkAdapterNames(hooks:Array<CollectedHook>, pages:Array<CollectedSettingsPage>):Void {
		if (pages.length == 0) {
			return;
		}
		var generated = SettingsPage.registrationMethods();
		for (page in pages) {
			generated = generated.concat(SettingsPage.adapterMethods(page.slug, [for (setting in page.settings) setting.name]));
		}
		for (hook in hooks) {
			final name = hook.callback.methodName.toLowerCase();
			for (method in generated) {
				if (method == name) {
					Context.error("Hook callback "
						+ qualified(hook.callback)
						+ " has the name of the PHP adapter method "
						+ method
						+ " that WordPressHx generates for a settings page; PHP method names are case-insensitive, so rename the callback",
						hook.callback.reference);
				}
			}
		}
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

	/** Type each listed registration in source order; that order is the native registration order. */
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
					macro $v{nativeType(argument.t, role + " argument " + argument.name, field.pos)}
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

	static function staticCallback(expression:Expr, contract:HookContract, label:String):CollectedCallback {
		final reference = staticMethod(expression, label);
		final methodName = reference.field.name;
		final signature = switch Context.follow(reference.field.type) {
			case TFun(arguments, result): {arguments: arguments, result: result};
			case _: Context.error(label + " callback must be a statically typed function", expression.pos);
		};
		final display = reference.className + "." + methodName;
		final parameters = checkParameters(signature.arguments, contract, label, display, expression.pos);
		final returnType = checkResult(signature.result, contract, label, display, expression.pos);
		return {
			className: reference.className,
			methodName: methodName,
			parameters: parameters,
			returnType: returnType,
			location: reference.location,
			reference: expression.pos
		};
	}

	/**
		A reference to a named public static method of a primary project class
		in a project source root: the only Haxe code a generated PHP adapter
		calls.
	**/
	static function staticMethod(expression:Expr, label:String):{className:String, field:ClassField, location:SourceLocation} {
		final typed = Context.typeExpr(expression);
		return switch unwrap(typed).expr {
			case TField(_, FStatic(ownerReference, fieldReference)):
				final owner = ownerReference.get();
				final field = fieldReference.get();
				final className = owner.pack.concat([owner.name]).join(".");
				if (owner.module != className || owner.isPrivate || owner.isExtern || owner.params.length != 0 || !field.isPublic
					|| field.params.length != 0 || owner.meta.has(":native") || field.meta.has(":native")) {
					Context.error(label + " callback must be a public static method on a primary project class", expression.pos);
				}
				switch field.kind {
					case FMethod(MethNormal):
					case _:
						Context.error(label + " callback must be a normal static method, not inline, dynamic, or macro", expression.pos);
				}
				final location = sourceLocation(field.pos);
				requireProjectSource(location.path, label + " callback " + className + "." + field.name, expression.pos);
				final lowered = field.name.toLowerCase();
				if (lowered == "registerrestroutes" || lowered == "registerblocks" || StringTools.startsWith(field.name, "__")) {
					Context.error(label + " callback name " + field.name + " is reserved in the generated PHP adapter; rename the method", expression.pos);
				}
				{className: className, field: field, location: location};
			case TFunction(_):
				Context.error(label
					+
					" callback must be a named public static method: WordPress removes a callback by its exact identity, which an anonymous function does not have",
					expression.pos);
			case _:
				Context.error(label + " callback must be a public static method reference", expression.pos);
		};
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

	static function checkParameters(arguments:Array<{name:String, opt:Bool, t:Type}>, contract:HookContract, label:String, display:String,
			position:Position):Array<CollectedParameter> {
		if (arguments.length > contract.arguments.length) {
			Context.error(label + " callback " + display + " accepts " + count(arguments.length, "argument") + ", but WordPress passes at most "
				+ count(contract.arguments.length, "argument") + " to `" + contract.name + "` " + contractSignature(contract),
				position);
		}
		if (contract.isFilter && arguments.length == 0) {
			Context.error(label
				+ " callback "
				+ display
				+ " must accept the filtered value `"
				+ contract.arguments[0].name
					+ ":"
					+ TypeTools.toString(contract.arguments[0].t)
					+ "` as its first parameter",
				position);
		}
		final parameters:Array<CollectedParameter> = [];
		for (index in 0...arguments.length) {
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
		return parameters;
	}

	static function checkResult(result:Type, contract:HookContract, label:String, display:String, position:Position):String {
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
		final type = nativeType(result, label + " callback " + display + " return", position);
		if (!Context.unify(result, contract.result)) {
			Context.error(label + " callback " + display + " returns " + type + ", but `" + contract.name + "` filters a " + expected + " value", position);
		}
		return type;
	}

	/** The closed Haxe value types the generated public PHP adapter can declare natively. */
	static function nativeType(type:Type, role:String, position:Position):String {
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
			+ ',"description":'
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
				+ ',"schema":"wordpress-hx.plugin-plan.v4"'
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
					+ ',"version":'
					+ Json.stringify(plugin.version)
					+ "}";
	}

	static function encodeHook(hook:CollectedHook):String {
		return '{"callback":' + encodeCallback(hook.callback) + ',"hook":' + Json.stringify(hook.hook) + ',"kind":'
			+ Json.stringify(hook.isFilter ? "filter" : "action") + ',"priority":' + hook.priority + "}";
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
		return '{"capability":'
			+ Json.stringify(page.capability)
			+ encodeLocation(page.location)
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
