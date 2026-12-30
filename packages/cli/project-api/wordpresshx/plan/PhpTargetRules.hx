package wordpresshx.plan;

import wordpresshx.plan.PluginPlan;

/**
	The PHP emitter's rules for the values of a plugin plan, shared by the
	`WordPress.plugin` macro and the wphx plan reader.

	The emitter turns every hook callback, route handler, permission check,
	and settings page into a method of one PHP adapter class named after the
	plan's Haxe names, so the names it generates must not collide and the
	names it copies must be valid in PHP. `PluginPlanRules` holds the rules
	that do not depend on the emitter.
**/
final class PhpTargetRules {
	static final NAMESPACE = ~/^[A-Z_][A-Za-z0-9_]*(?:\\[A-Z_][A-Za-z0-9_]*)*$/;

	/** The PHP superglobals, which PHP does not allow as parameter names. */
	public static final SUPERGLOBALS = [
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

	/** Route parameter names that the generated REST adapter uses for its own variables, or that PHP reserves. */
	public static final REST_ADAPTER_VARIABLES = ["request", "record", "this"];

	/** The dynamic block render adapter's parameter, which holds the attributes WordPress passes. */
	public static inline final BLOCK_ATTRIBUTES_VARIABLE = "block_attributes";

	/** The render adapter's variable for the result of the block's loader. */
	public static inline final BLOCK_LOADED_VARIABLE = "loaded_data";

	/** The render adapter's parameter for the block's inner content, `$content` in a render.php. */
	public static inline final BLOCK_CONTENT_VARIABLE = "block_content";

	/** The render adapter's parameter for the `WP_Block` being rendered, `$block` in a render.php. */
	public static inline final BLOCK_INSTANCE_VARIABLE = "block_instance";

	/** The render adapter's variable for the context values the `WP_Block` holds. */
	public static inline final BLOCK_CONTEXT_VARIABLE = "block_context";

	/**
		Attribute and context field names that the render adapter uses for its
		own variables. It stores each attribute and each context value in a
		PHP variable of the field's name, so a field with one of these names
		would overwrite that variable.
	**/
	public static final BLOCK_RENDER_VARIABLES = [
		BLOCK_ATTRIBUTES_VARIABLE,
		BLOCK_LOADED_VARIABLE,
		BLOCK_CONTENT_VARIABLE,
		BLOCK_INSTANCE_VARIABLE,
		BLOCK_CONTEXT_VARIABLE
	];

	/** The private adapter method that reads the items of a Haxe `Array` that a route answers. */
	public static inline final ITEMS_METHOD = "haxe_items";

	/** The private adapter method that decides whether markup prints a post's rendered content as it is. */
	public static inline final RENDERED_METHOD = "rendered_content";

	/** The class of the private runtime that knows what `Posts.renderedContent` made in this request. */
	public static inline final RENDERED_CLASS = "wordpresshx.api._php.PhpRenderedContent";

	/** The function of `RENDERED_CLASS` that says whether WordPress rendered a text. */
	public static inline final RENDERED_FUNCTION = "isOwnPage";

	/** The class of the private runtime that copies the `WP_Post` that a hook passed into a `HookPost`. */
	public static inline final HOOK_POSTS_CLASS = "wordpresshx.api._php.PhpHookPosts";

	/** The function of `HOOK_POSTS_CLASS` that copies it. */
	public static inline final HOOK_POSTS_FUNCTION = "passed";

	/** The private adapter method that checks a URL before markup writes it as a link. */
	public static inline final URL_METHOD = "checked_url";

	/** The adapter's helper that gives a dynamic block's root element core's block wrapper attributes. */
	public static inline final BLOCK_WRAPPER_METHOD = "block_wrapper";

	/** Methods that the adapter class declares for itself, compared as `adapterMethodKey` compares names. */
	static final ADAPTER_METHODS = [
		"registerrestroutes",
		"registerblocks",
		"enqueueeditorextensions",
		"editorpostmetasettings",
		ITEMS_METHOD,
		RENDERED_METHOD,
		URL_METHOD,
		BLOCK_WRAPPER_METHOD
	];

	/**
		The words that PHP reserves, which no part of a namespace may be,
		compared without letter case: the List of Keywords and the
		compile-time constants of the PHP manual (php.net, as of PHP 8.5).

		PHP 7.4 does not accept any of them as a part of a namespace name,
		except three that later versions added: `match` (PHP 8.0) and
		`readonly` (PHP 8.1), which PHP 7.4 and 8.4 accept in a namespace but
		reflaxe.php refuses (its `-D reflaxe_php_namespace` check), and
		`__PROPERTY__` (PHP 8.4), which no slug can give. The list must hold
		every word that reflaxe.php refuses, or a default markup namespace
		would not compile.

		The manual's Other reserved words (`int`, `string`, `null` and the
		other type names) are not here, although that page says they were
		prohibited in namespaces before PHP 8.0: PHP 7.4.33 accepts each of
		them in every part of a namespace, and so does reflaxe.php, so adding
		them would only change working namespaces such as `String\Theory`.
		Of that list only `self` and `parent` are refused, as a whole name
		(`RESERVED_NAMES`).
	**/
	static final RESERVED_WORDS = [
		"__halt_compiler",
		"abstract",
		"and",
		"array",
		"as",
		"break",
		"callable",
		"case",
		"catch",
		"class",
		"clone",
		"const",
		"continue",
		"declare",
		"default",
		"die",
		"do",
		"echo",
		"else",
		"elseif",
		"empty",
		"enddeclare",
		"endfor",
		"endforeach",
		"endif",
		"endswitch",
		"endwhile",
		"eval",
		"exit",
		"extends",
		"final",
		"finally",
		"fn",
		"for",
		"foreach",
		"function",
		"global",
		"goto",
		"if",
		"implements",
		"include",
		"include_once",
		"instanceof",
		"insteadof",
		"interface",
		"isset",
		"list",
		"match",
		"namespace",
		"new",
		"or",
		"print",
		"private",
		"protected",
		"public",
		"readonly",
		"require",
		"require_once",
		"return",
		"static",
		"switch",
		"throw",
		"trait",
		"try",
		"unset",
		"use",
		"var",
		"while",
		"xor",
		"yield",
		"__class__",
		"__dir__",
		"__file__",
		"__function__",
		"__line__",
		"__method__",
		"__namespace__",
		"__property__",
		"__trait__"
	];

	/**
		Names that PHP 7.4 does not accept as a whole namespace name ("Cannot
		use 'Self' as namespace name"), compared without letter case. A longer
		namespace may have them as a part, such as `Self\Help`.
	**/
	static final RESERVED_NAMES = ["self", "parent"];

	/** A relative PHP namespace that PHP 7.4 and later accept, such as `Recipe\Cards`. */
	public static function validNamespace(namespace:String):Bool {
		return PluginPlanRules.whole(NAMESPACE, namespace) && reservedPart(namespace) == null;
	}

	/**
		The first part of `namespace` that PHP does not accept there: a word
		that PHP reserves, or the whole name when it is `Self` or `Parent`.
		Null when there is none.
	**/
	public static function reservedPart(namespace:String):Null<String> {
		final parts = namespace.split("\\");
		for (part in parts) {
			if (reservedWord(part)) {
				return part;
			}
		}
		return parts.length == 1 && RESERVED_NAMES.indexOf(namespace.toLowerCase()) >= 0 ? namespace : null;
	}

	/**
		The namespace a plugin gets when its declaration names none:
		`namespaceOf` the words of its slug, so `recipe-cards` gets
		`Recipe\Cards`, `2fa-tools` gets `P2fa\Tools` and `echo-press` gets
		`Echo_\Press`.
	**/
	public static function defaultNamespace(slug:String):String {
		return namespaceOf(PluginPlanRules.titleWords(slug));
	}

	/**
		The namespace a theme gets when its declaration names none: a
		plugin's, with `_Theme` after the last word, so `quiet-press` gets
		`Quiet\Press_Theme` and `quiet-list` gets `Quiet\List_Theme`. A site
		can run a plugin and a theme of one slug, and PHP has one class of a
		name, so one would run the other's code (wordpresshx-fg9p). A slug
		has no `_`, so no plugin gets this name from its slug, as
		`quiet-press-theme` would get `Quiet\Press\Theme`.
	**/
	public static function defaultThemeNamespace(slug:String):String {
		final words = PluginPlanRules.titleWords(slug);
		words[words.length - 1] += "_Theme";
		return namespaceOf(words);
	}

	/**
		A namespace with one part for each of `words` (letters, digits and
		`_`): each word capitalized, `P` before a word that starts with a
		digit, and `_` after a word that PHP reserves, so `class` gives
		`Class_`; then `_` after a whole name that PHP refuses, so the one
		word `self` gives `Self_`, but `self` and `help` give `Self\Help`. A
		slug word has no `_`, so the `_` never makes the namespaces of two
		slugs equal.
	**/
	public static function namespaceOf(words:Array<String>):String {
		final namespace = [
			for (word in words) {
				final part = upperFirst(word.charCodeAt(0) >= "0".code && word.charCodeAt(0) <= "9".code ? "P" + word : word);
				reservedWord(part) ? part + "_" : part;
			}
		].join("\\");
		return reservedPart(namespace) == null ? namespace : namespace + "_";
	}

	/** Whether PHP reserves the word `part`, so that no namespace may have it as a part. */
	public static function reservedWord(part:String):Bool {
		return RESERVED_WORDS.indexOf(part.toLowerCase()) >= 0;
	}

	public static function isSuperglobal(name:String):Bool {
		return SUPERGLOBALS.indexOf(name) >= 0;
	}

	/** A parameter name PHP accepts: neither `$this` nor a superglobal. */
	public static function acceptsParameter(name:String):Bool {
		return name != "this" && !isSuperglobal(name);
	}

	/** PHP method names are case-insensitive: two names with the same key are the same method. */
	public static function adapterMethodKey(name:String):String {
		return name.toLowerCase();
	}

	/** A Haxe method name that the adapter cannot copy: one of its own methods, or a PHP magic method name. */
	public static function reservedAdapterMethod(name:String):Bool {
		return ADAPTER_METHODS.indexOf(adapterMethodKey(name)) >= 0 || StringTools.startsWith(name, "__");
	}

	/**
		The adapter method that WordPress calls as a dynamic block's
		`render_callback`: `render` and the name after the slash in
		PascalCase, so `recipe-cards/recipe-card` gets `renderRecipeCard`.
	**/
	public static function renderMethod(blockName:String):String {
		return "render" + [
			for (part in blockName.substr(blockName.indexOf("/") + 1).split("-"))
				if (part.length > 0) upperFirst(part)
		].join("");
	}

	/**
		The private adapter method that calls a dynamic block's loader and
		rebuilds its result for the render function: `load` and the name
		after the slash in PascalCase, so `recipe-cards/latest-recipes` gets
		`loadLatestRecipes`.
	**/
	public static function loadMethod(blockName:String):String {
		return "load" + renderMethod(blockName).substr("render".length);
	}

	/** The adapter method that checks one route capability; capabilities are lowercase, so distinct ones never collide. */
	public static function permissionMethod(capability:String):String {
		return "can_" + capability;
	}

	/** The adapter methods that register the plugin's ability category and its abilities, each on WordPress's own action for it. */
	public static inline final ABILITY_CATEGORY_METHOD = "register_ability_category";

	public static inline final ABILITIES_METHOD = "register_abilities";

	/** The adapter method that runs an ability through its route's adapter method. */
	public static function abilityMethod(name:String):String {
		return "run_ability_" + name.split("-").join("_");
	}

	/** The private adapter method that returns an ability's input schema. */
	public static function abilityInputMethod(name:String):String {
		return "ability_input_" + name.split("-").join("_");
	}

	/** The adapter method that asks a route's permission check for its abilities. */
	public static function abilityPermissionMethod(capability:String):String {
		return "ability_" + permissionMethod(capability);
	}

	/** Every adapter method generated for the abilities of `routes`. */
	public static function abilityMethods(routes:Array<PluginRoute>):Array<String> {
		final names = [];
		for (route in routes) {
			final ability = route.ability;
			if (ability == null) {
				continue;
			}
			names.push(abilityMethod(ability.name));
			names.push(abilityInputMethod(ability.name));
			switch route.permission {
				case RouteCapability(capability):
					names.push(abilityPermissionMethod(capability));
				case RoutePublic:
			}
		}
		return names.length == 0 ? names : [ABILITY_CATEGORY_METHOD, ABILITIES_METHOD].concat(names);
	}

	/** The adapter method that returns an option's stored value as its field shows it; every generated reader of the option calls it. */
	public static function settingReadMethod(optionName:String):String {
		return "setting_" + optionName;
	}

	/** The adapter methods that register every page (on `admin_menu`), every setting (on `init`), and every section and field (on `admin_init`). */
	public static function settingsRegistrationMethods():Array<String> {
		return ["register_settings_pages", "register_settings", "register_settings_fields"];
	}

	/**
		The adapter methods generated for one settings page: its render
		method, then three per setting, then, when its intro has a loader
		(`introLoader`), the method that calls the loader.
	**/
	public static function settingsPageMethods(slug:String, optionNames:Array<String>, introLoader:Bool):Array<String> {
		final names = ["render_" + slug.split("-").join("_")];
		for (option in optionNames) {
			names.push("field_" + option);
			names.push("sanitize_" + option);
			names.push(settingReadMethod(option));
		}
		if (introLoader) {
			names.push(introLoadMethod(slug));
		}
		return names;
	}

	/**
		The adapter methods that register every post type and its meta (on
		`init`), and that register them and flush the rewrite rules when the
		plugin is activated, and unregister them and flush when it is
		deactivated.
	**/
	public static function postTypeRegistrationMethods():Array<String> {
		return ["register_post_types", "activate_post_types", "deactivate_post_types"];
	}

	/** The adapter method that registers every taxonomy, on `init` before the post types. */
	public static inline final TAXONOMY_REGISTRATION_METHOD = "register_taxonomies";

	/**
		The adapter methods that a plugin with post types (`postTypes`), with
		taxonomies (`taxonomies`), or both declares for them: the two
		registrations, then the activation and deactivation methods, which
		register or unregister both and flush the rewrite rules.
	**/
	public static function contentRegistrationMethods(postTypes:Bool, taxonomies:Bool):Array<String> {
		final names = postTypeRegistrationMethods();
		final result = [];
		if (taxonomies) {
			result.push(TAXONOMY_REGISTRATION_METHOD);
		}
		if (postTypes) {
			result.push(names[0]);
		}
		if (postTypes || taxonomies) {
			result.push(names[1]);
			result.push(names[2]);
		}
		return result;
	}

	/**
		The adapter methods generated for the post meta of one post type: for
		each field its sanitize callback, then its auth callback, and, when a
		field needs a capability (`gated`), the filter of the type's REST
		updates. A field name has letters only, so the last `_` separates the
		post type name from it; PHP method names ignore case, so the fields of
		one post type may not differ only in case, and then two meta values
		never share a name.
	**/
	public static function postMetaMethods(postType:String, fields:Array<String>, gated:Bool):Array<String> {
		final names = [];
		for (field in fields) {
			names.push(metaSanitizeMethod(postType, field));
			names.push(metaAuthMethod(postType, field));
		}
		if (gated) {
			names.push(metaRestUnchangedMethod(postType));
		}
		return names;
	}

	/**
		The adapter method that WordPress calls on `rest_pre_insert_<type>`
		to leave out of a REST update the unchanged values of the type's meta
		that need a capability.
	**/
	public static function metaRestUnchangedMethod(postType:String):String {
		return "meta_rest_unchanged_" + postType;
	}

	/** The adapter method that WordPress calls to sanitize one post meta value. */
	public static function metaSanitizeMethod(postType:String, field:String):String {
		return "meta_sanitize_" + postType + "_" + field.toLowerCase();
	}

	/** The adapter method that WordPress calls to decide who may write one post meta value. */
	public static function metaAuthMethod(postType:String, field:String):String {
		return "meta_auth_" + postType + "_" + field.toLowerCase();
	}

	/**
		The adapter method that WordPress calls on `admin_notices` to show one
		admin notice: `notice_` and the words of its function's name joined
		by `_` (`PluginPlanRules.noticeName`), so `greetingNotice` gets
		`notice_greeting_notice`. Two notices whose functions give one name
		would also share one HTML id, which the checks refuse.
	**/
	public static function noticeMethod(methodName:String):String {
		return "notice_" + PluginPlanRules.noticeName(methodName).split("-").join("_");
	}

	/** The adapter method that registers every admin page, on `admin_menu`. */
	public static inline final ADMIN_PAGES_METHOD = "register_admin_pages";

	/** The adapter method that prints one admin page. */
	public static function adminPageMethod(slug:String):String {
		return "admin_page_" + slug.split("-").join("_");
	}

	/** The private adapter method that calls an admin page's loader and rebuilds its result. */
	public static function adminPageLoadMethod(slug:String):String {
		return "load_" + adminPageMethod(slug);
	}

	/** The adapter method that WordPress calls on `admin_post_<name>`. */
	public static function adminActionMethod(name:String):String {
		return "admin_action_" + name.split("-").join("_");
	}

	/** The private adapter method that calls an admin action's function with checked values. */
	public static function adminActionRunMethod(name:String):String {
		return "run_" + adminActionMethod(name);
	}

	/** The generated class of the private runtime that reads the posts that the forms of admin pages name. */
	public static inline final FORM_POSTS_CLASS = "wordpresshx.privateentry.FormPosts";

	/** The function of `FORM_POSTS_CLASS` that reads a post of the post type `name`. */
	public static function formPostFunction(name:String):String {
		return "post_" + name;
	}

	/** The private adapter method that gives a post of the post type `name` when the current user may edit it. */
	public static function formPostMethod(name:String):String {
		return "form_post_" + name;
	}

	/**
		The adapter methods generated for a plugin's admin pages, given each
		page's slug, whether it has a loader, and its actions' names, and the
		names of the plugin's post types, which its forms can name.
	**/
	public static function adminPageMethods(pages:Array<{slug:String, loads:Bool, actions:Array<String>}>, postTypes:Array<String>):Array<String> {
		if (pages.length == 0) {
			return [];
		}
		final names = [ADMIN_PAGES_METHOD].concat([for (postType in postTypes) formPostMethod(postType)]);
		for (page in pages) {
			names.push(adminPageMethod(page.slug));
			if (page.loads) {
				names.push(adminPageLoadMethod(page.slug));
			}
			for (action in page.actions) {
				names.push(adminActionMethod(action));
				names.push(adminActionRunMethod(action));
			}
		}
		return names;
	}

	/** The private adapter method that calls a settings page intro's loader and rebuilds its result. */
	public static function introLoadMethod(slug:String):String {
		return "load_" + slug.split("-").join("_");
	}

	static function upperFirst(value:String):String {
		return value.substr(0, 1).toUpperCase() + value.substr(1);
	}
}
