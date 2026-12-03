package wordpresshx.cli.project;

import wordpresshx.cli.CliFailure;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonParser.JsonParseError;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.closedjson.JsonValue.JsonField;
import wordpress.hx.compiler.php.profile.WordPressHookKind;
import wordpresshx.WordPress.UpdateUriRules;
import wordpresshx.cli.project.PluginBlockRender.PluginRenderSettings;

/** Decode the macro handoff into a concrete validated project type. */
class PluginPlanReader {
	static final SLUG = ~/^[a-z0-9]+(?:-[a-z0-9]+)*$/;
	static final VERSION = ~/^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?$/;
	static final NAMESPACE = ~/^[A-Z_][A-Za-z0-9_]*(?:\\[A-Z_][A-Za-z0-9_]*)*$/;
	static final SOURCE_PATH = ~/^[A-Za-z0-9._@+\/-]+$/;
	static final HAXE_TYPE = ~/^[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*$/;
	static final HAXE_FIELD = ~/^[A-Za-z_][A-Za-z0-9_]*$/;
	static final HOOK_NAME = ~/^[a-z0-9_]+$/;
	static final SIGNED_INTEGER = ~/^-?(?:0|[1-9][0-9]*)$/;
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
	static final RESERVED_ADAPTER_METHODS = ["registerrestroutes", "registerblocks"];
	static final OPTION_NAME = ~/^[a-z][a-z0-9_]*$/;
	static final DISPLAY_TEXT = ~/^[A-Za-z0-9 .,:;!?()'_\/-]+$/;
	static final BLOCK_NAME = ~/^[a-z][a-z0-9-]*\/[a-z][a-z0-9-]*$/;

	/** The reviewed capabilities a settings page can require; the same closed set as `wordpresshx.WordPress.Capability`. */
	static final CAPABILITIES:Array<String> = [wordpresshx.WordPress.SettingsCapability.ManageOptions];

	/** The reviewed contracts, expanded at compile time from the same `Hooks` declarations the macro uses. */
	static final CONTRACTS:Array<wordpresshx.WordPress.HookContractRow> = wordpresshx.WordPress.Hooks.contracts();

	public static function decode(source:String, context:ProjectContext):PluginPlan {
		try {
			final fields = switch JsonParser.parse(source) {
				case ObjectValue(values): values;
				case _: return invalid("plugin compiler plan must be an object");
			};
			exact(fields, [
				"author",
				"blockRenders",
				"description",
				"endColumn",
				"endLine",
				"hooks",
				"kind",
				"license",
				"name",
				"namespace",
				"profile",
				"routes",
				"schema",
				"settingsPages",
				"slug",
				"sourcePath",
				"startColumn",
				"startLine",
				"updateUri",
				"version"
			]);
			expect(text(fields, "schema"), "wordpress-hx.plugin-plan.v7", "plugin plan schema");
			expect(text(fields, "kind"), "plugin", "plugin plan kind");
			final slug = text(fields, "slug");
			final projectId = configuredProjectId(context);
			expect(slug, projectId, "plugin plan identity");
			if (!SLUG.match(slug)) {
				return invalid("plugin plan slug is outside the WordPress policy");
			}
			final profile = text(fields, "profile");
			expect(profile, context.profileId(), "plugin plan profile");
			expect(profile, "wp70-release", "plugin producer profile");
			final name = header(text(fields, "name"), "name");
			final description = header(text(fields, "description"), "description");
			final version = header(text(fields, "version"), "version");
			if (!VERSION.match(version)) {
				return invalid("plugin version is not an exact semantic version");
			}
			final author = header(text(fields, "author"), "author");
			final license = header(text(fields, "license"), "license");
			final updateUri = text(fields, "updateUri");
			if (updateUri != UpdateUriRules.NONE && !UpdateUriRules.validUri(updateUri)) {
				return invalid("plugin updateUri is neither false nor an https URI with a host");
			}
			final namespace = text(fields, "namespace");
			if (!NAMESPACE.match(namespace)) {
				return invalid("plugin namespace is not a relative PHP namespace");
			}
			final sourcePath = text(fields, "sourcePath");
			if (!SOURCE_PATH.match(sourcePath) || StringTools.startsWith(sourcePath, "/") || sourcePath.split("/").indexOf("..") >= 0) {
				return invalid("plugin source path is not project-relative");
			}
			final startLine = positive(fields, "startLine");
			final startColumn = positive(fields, "startColumn");
			final endLine = positive(fields, "endLine");
			final endColumn = positive(fields, "endColumn");
			if (endLine < startLine || (endLine == startLine && endColumn < startColumn)) {
				return invalid("plugin source range is reversed");
			}
			// Settings first: hook callbacks, route handlers, and render functions may take them as parameters.
			final prefix = wordpresshx.WordPress.Setting.optionPrefix(slug);
			final callbacks = new Map<String, PluginHookCallback>();
			final settingsPages = decodeSettingsPages(fields, context, slug, callbacks, prefix);
			final settings = new Map<String, PluginSetting>();
			for (page in settingsPages) {
				for (setting in page.settings) {
					settings.set(setting.name, setting);
				}
			}
			final hooks = decodeHooks(fields, context, callbacks, prefix, settings);
			final routes = decodeRoutes(fields, context, hooks, prefix, settings);
			checkAdapterNames(hooks, routes, settingsPages);
			final blockRenders = decodeBlockRenders(fields, context, settings);
			return new PluginPlan(slug, profile, name, description, version, author, license, namespace, sourcePath, startLine, startColumn, endLine,
				endColumn, hooks, routes, settingsPages, updateUri, blockRenders);
		} catch (error:JsonParseError) {
			return invalid("plugin compiler plan is malformed: " + error.message);
		}
	}

	/**
		Decode the ordered hook list. A project macro can rewrite this JSON, so it
		is a trust boundary: recheck each registration against the reviewed
		contract table and the adapter naming rules before emitting PHP.
	**/
	static function decodeHooks(fields:Array<JsonField>, context:ProjectContext, callbacks:Map<String, PluginHookCallback>, prefix:String,
			settings:Map<String, PluginSetting>):Array<PluginHook> {
		final values = switch field(fields, "hooks") {
			case ArrayValue(items): items;
			case _: return invalid("plugin compiler plan hooks must be an array");
		};
		final adapterMethods = new Map<String, String>();
		final registrations = new Map<String, Bool>();
		final hooks:Array<PluginHook> = [];
		for (value in values) {
			final hookFields = objectFields(value, "plugin compiler plan hook");
			exact(hookFields, ["callback", "hook", "kind", "priority"]);
			final kind = switch text(hookFields, "kind") {
				case "action": Action;
				case "filter": Filter;
				case _: return invalid("plugin hook kind must be action or filter");
			};
			final hookName = text(hookFields, "hook");
			if (!HOOK_NAME.match(hookName)) {
				return invalid("plugin hook name is outside the reviewed hook contract alphabet");
			}
			final priority = signedInteger(hookFields, "priority");
			final callback = sharedCallback(decodeCallback(field(hookFields, "callback"), context, prefix), callbacks);
			checkSettingParameters(callback.parameters, settings, "plugin hook callback " + callback.identity());
			final adapterMethod = callback.methodName.toLowerCase();
			final adapterOwner = adapterMethods.get(adapterMethod);
			if (adapterOwner != null && adapterOwner != callback.identity()) {
				return invalid("two plugin hook callbacks share one PHP adapter method name");
			}
			adapterMethods.set(adapterMethod, callback.identity());
			checkContract(kind, hookName, callback);
			final registration = hookName + "\x00" + priority + "\x00" + callback.identity();
			if (registrations.exists(registration)) {
				return invalid("plugin hook registration is duplicated");
			}
			registrations.set(registration, true);
			hooks.push(new PluginHook(kind, hookName, priority, callback));
		}
		return hooks;
	}

	/** One Haxe method has one signature wherever the plan references it; later references share the first. */
	static function sharedCallback(callback:PluginHookCallback, callbacks:Map<String, PluginHookCallback>):PluginHookCallback {
		final previous = callbacks.get(callback.identity());
		if (previous == null) {
			callbacks.set(callback.identity(), callback);
			return callback;
		}
		if (!sameSignature(previous, callback)) {
			return invalid("one plugin callback has two different signatures");
		}
		return previous;
	}

	/**
		Decode the settings pages and recheck what the macro checked: closed
		capabilities, prefixed slugs and option names, display text WordPress
		prints as HTML, and `(value:T) -> T` sanitize callbacks with T a
		String or a Bool.
	**/
	static function decodeSettingsPages(fields:Array<JsonField>, context:ProjectContext, pluginSlug:String, callbacks:Map<String, PluginHookCallback>,
			prefix:String):Array<PluginSettingsPage> {
		final values = switch field(fields, "settingsPages") {
			case ArrayValue(items): items;
			case _: return invalid("plugin compiler plan settingsPages must be an array");
		};
		final optionPrefix = prefix;
		final slugs = new Map<String, Bool>();
		final options = new Map<String, Bool>();
		final pages:Array<PluginSettingsPage> = [];
		for (value in values) {
			final pageFields = objectFields(value, "plugin settings page");
			exact(pageFields, [
				"capability",
				"endColumn",
				"endLine",
				"intro",
				"menuTitle",
				"settings",
				"slug",
				"sourcePath",
				"startColumn",
				"startLine",
				"title"
			]);
			final slug = text(pageFields, "slug");
			if (!SLUG.match(slug) || (slug != pluginSlug && !StringTools.startsWith(slug, pluginSlug + "-"))) {
				return invalid("plugin settings page slug must be the plugin slug or start with it");
			}
			if (wordpresshx.WordPress.SettingsPage.coreGroups().indexOf(slug) >= 0) {
				return invalid("plugin settings page slug is a WordPress settings group");
			}
			if (slugs.exists(slug)) {
				return invalid("plugin settings page slug is duplicated");
			}
			slugs.set(slug, true);
			final capability = text(pageFields, "capability");
			if (CAPABILITIES.indexOf(capability) < 0) {
				return invalid("plugin settings page capability is not a reviewed WordPress capability");
			}
			final title = displayText(text(pageFields, "title"), "title");
			final menuTitle = displayText(text(pageFields, "menuTitle"), "menu title");
			final location = sourceRange(pageFields, context, "plugin settings page");
			final settingValues = switch field(pageFields, "settings") {
				case ArrayValue(items) if (items.length > 0): items;
				case _: return invalid("plugin settings page settings must be a non-empty array");
			};
			final settings:Array<PluginSetting> = [];
			for (settingValue in settingValues) {
				final settingFields = objectFields(settingValue, "plugin setting");
				exact(settingFields, [
					"endColumn",
					"endLine",
					"label",
					"name",
					"sanitize",
					"sourcePath",
					"startColumn",
					"startLine",
					"type"
				]);
				final name = text(settingFields, "name");
				if (!OPTION_NAME.match(name)
					|| !StringTools.startsWith(name, optionPrefix)
					|| name.length == optionPrefix.length
					|| name.length > 191) {
					return invalid("plugin setting name must be a lowercase option name that starts with the plugin slug");
				}
				if (options.exists(name)) {
					return invalid("plugin setting name is duplicated");
				}
				options.set(name, true);
				final label = displayText(text(settingFields, "label"), "setting label");
				final type = valueType(text(settingFields, "type"));
				if (type != HookString && type != HookBool) {
					return invalid("plugin setting type must be String or Bool");
				}
				final sanitize = sharedCallback(decodeCallback(field(settingFields, "sanitize"), context, prefix), callbacks);
				if (sanitize.parameters.length != 1 || sanitize.parameters[0].type != type || sanitize.returnType != type) {
					return invalid("plugin setting sanitize callback " + sanitize.identity() + " must accept and return the setting type");
				}
				final settingLocation = sourceRange(settingFields, context, "plugin setting");
				settings.push(new PluginSetting(name, label, sanitize, settingLocation.path, settingLocation.startLine, settingLocation.startColumn,
					settingLocation.endLine, settingLocation.endColumn));
			}
			final intro = switch field(pageFields, "intro") {
				case NullValue: null;
				case introValue: sharedCallback(decodeCallback(introValue, context, prefix), callbacks);
			};
			if (intro != null && !takesSettings(intro, settings)) {
				return invalid("plugin settings page intro "
					+ intro.identity()
					+ " must return ServerMarkup and take the value of each setting of the page, named after its option, in order");
			}
			pages.push(new PluginSettingsPage(slug, title, menuTitle, capability, settings, location.path, location.startLine, location.startColumn,
				location.endLine, location.endColumn, intro));
		}
		return pages;
	}

	/**
		An intro returns ServerMarkup, which decodeCallback admits only from the
		markup package, and takes one parameter per setting with the option's
		name and the setting's type, in the page's order.
	**/
	static function takesSettings(intro:PluginHookCallback, settings:Array<PluginSetting>):Bool {
		if (intro.returnType != HookMarkup || intro.parameters.length != settings.length) {
			return false;
		}
		for (index in 0...settings.length) {
			if (intro.parameters[index].name != settings[index].name || intro.parameters[index].type != settings[index].valueType()) {
				return false;
			}
		}
		return true;
	}

	/**
		Recheck what the macro checked for the setting parameters of a hook
		callback or route handler: they come after every other parameter, and
		each names a declared setting and has its type, so the adapter's
		setting method returns exactly the parameter's type.
	**/
	static function checkSettingParameters(parameters:Array<PluginHookParameter>, settings:Map<String, PluginSetting>, label:String):Void {
		final names = new Map<String, Bool>();
		var afterSetting = false;
		for (parameter in parameters) {
			if (names.exists(parameter.name)) {
				invalid(label + " has two parameters named " + parameter.name);
			}
			names.set(parameter.name, true);
			if (!parameter.setting) {
				if (afterSetting) {
					invalid(label + " parameter " + parameter.name + " follows a setting parameter");
				}
				continue;
			}
			afterSetting = true;
			final setting = settings.get(parameter.name);
			if (setting == null) {
				invalid(label + " parameter " + parameter.name + " is not a setting of the plugin");
			} else if (setting.valueType() != parameter.type) {
				invalid(label + " parameter " + parameter.name + " does not have the type of the setting " + parameter.name);
			}
		}
	}

	/**
		The settings each dynamic block's render function takes after its
		attributes. The editor entry names the render function and the stock
		compile records its settings; the reflaxe.php compile later checks the
		whole signature against the attributes and these settings, so a
		rewritten entry that still names declared settings fails there.
	**/
	static function decodeBlockRenders(fields:Array<JsonField>, context:ProjectContext, settings:Map<String, PluginSetting>):Array<PluginRenderSettings> {
		final values = switch field(fields, "blockRenders") {
			case ArrayValue(items): items;
			case _: return invalid("plugin compiler plan blockRenders must be an array");
		};
		final blocks = new Map<String, Bool>();
		final renders:Array<PluginRenderSettings> = [];
		for (value in values) {
			final renderFields = objectFields(value, "plugin block render");
			exact(renderFields, ["block", "className", "methodName", "settings"]);
			final block = text(renderFields, "block");
			if (!BLOCK_NAME.match(block) || blocks.exists(block)) {
				return invalid("plugin block render names an invalid or duplicated block");
			}
			blocks.set(block, true);
			final className = text(renderFields, "className");
			final methodName = text(renderFields, "methodName");
			if (!HAXE_TYPE.match(className)
				|| !HAXE_FIELD.match(methodName)
				|| !StringTools.startsWith(className, PluginMarkupCompiler.packageName(context) + ".")) {
				return invalid("plugin block render of " + block + " is not a static method of the markup package");
			}
			final taken:Array<PluginSetting> = [];
			for (parameter in typedList(field(renderFields, "settings"), "plugin block render setting")) {
				final setting = settings.get(parameter.name);
				if (setting == null || setting.valueType() != parameter.type) {
					return invalid("plugin block render of " + block + " takes " + parameter.name + ", which is not a setting of the plugin with that type");
				}
				taken.push(setting);
			}
			renders.push({
				block: block,
				className: className,
				methodName: methodName,
				settings: taken
			});
		}
		return renders;
	}

	/**
		No hook callback, route handler, or generated permission check may take
		the name of a method generated for a settings page: they all become
		methods of one PHP adapter class, whose method names are
		case-insensitive.
	**/
	static function checkAdapterNames(hooks:Array<PluginHook>, routes:Array<PluginRoute>, pages:Array<PluginSettingsPage>):Void {
		if (pages.length == 0) {
			return;
		}
		var generated = wordpresshx.WordPress.SettingsPage.registrationMethods();
		for (page in pages) {
			generated = generated.concat(wordpresshx.WordPress.SettingsPage.adapterMethods(page.slug, [for (setting in page.settings) setting.name]));
		}
		final taken = new Map<String, String>();
		for (hook in hooks) {
			taken.set(hook.callback.methodName.toLowerCase(), "plugin hook callback " + hook.callback.identity());
		}
		for (route in routes) {
			taken.set(route.handler.methodName.toLowerCase(), "plugin route handler " + route.handler.identity());
			switch route.permission {
				case RouteCapability(capability):
					final method = wordpresshx.WordPress.RestRules.permissionMethod(capability);
					taken.set(method, "the generated permission check " + method);
				case RoutePublic:
			}
		}
		for (method in generated) {
			final owner = taken.get(method);
			if (owner != null) {
				invalid(owner + " has the name of a generated settings page adapter method");
			}
		}
	}

	static function sourceRange(fields:Array<JsonField>, context:ProjectContext, label:String):{
		path:String,
		startLine:Int,
		startColumn:Int,
		endLine:Int,
		endColumn:Int
	} {
		final path = text(fields, "sourcePath");
		if (!validSourcePath(path) || !belongsToSourceRoot(path, context.bootstrap.sourceRoots)) {
			return invalid(label + " must belong to a project source root");
		}
		final startLine = positive(fields, "startLine");
		final startColumn = positive(fields, "startColumn");
		final endLine = positive(fields, "endLine");
		final endColumn = positive(fields, "endColumn");
		if (endLine < startLine || (endLine == startLine && endColumn < startColumn)) {
			return invalid(label + " source range is reversed");
		}
		return {
			path: path,
			startLine: startLine,
			startColumn: startColumn,
			endLine: endLine,
			endColumn: endColumn
		};
	}

	/** WordPress prints menu titles and field labels as HTML; the macro admits only this plain-text alphabet. */
	static function displayText(value:String, label:String):String {
		if (StringTools.trim(value) != value || value.length == 0 || value.length > 100 || !DISPLAY_TEXT.match(value)) {
			return invalid("plugin settings " + label + " is outside the plain-text alphabet WordPress prints as HTML");
		}
		return value;
	}

	/**
		Decode the ordered route list with the same trust as hooks: recheck
		each route against the shared REST rules, the handler naming rules, and
		the reviewed `rest_api_init` contract that registers it.
	**/
	static function decodeRoutes(fields:Array<JsonField>, context:ProjectContext, hooks:Array<PluginHook>, prefix:String,
			settings:Map<String, PluginSetting>):Array<PluginRoute> {
		final values = switch field(fields, "routes") {
			case ArrayValue(items): items;
			case _: return invalid("plugin compiler plan routes must be an array");
		};
		if (values.length > 0) {
			// The adapter registers its routes with add_action('rest_api_init', registerRestRoutes, 10, 0):
			// a Void callback that accepts no arguments must fit the reviewed contract.
			checkContract(Action, "rest_api_init", new PluginHookCallback("wordpresshx.WordPress", "registerRestRoutes", [], HookVoid, "", 1, 1, 1, 1));
		}
		final adapterMethods = new Map<String, String>();
		for (hook in hooks) {
			adapterMethods.set(hook.callback.methodName.toLowerCase(), hook.callback.identity());
		}
		final handlers = new Map<String, PluginRouteHandler>();
		final registrations = new Map<String, Bool>();
		final routes:Array<PluginRoute> = [];
		for (value in values) {
			final routeFields = objectFields(value, "plugin compiler plan route");
			exact(routeFields, ["handler", "method", "namespace", "path", "permission"]);
			if (text(routeFields, "method") != "GET") {
				return invalid("plugin route method must be GET in this profile");
			}
			final namespace = text(routeFields, "namespace");
			if (!wordpresshx.WordPress.RestRules.validNamespace(namespace)) {
				return invalid("plugin route namespace is not a lowercase plugin/version prefix");
			}
			final path = text(routeFields, "path");
			final groups = switch wordpresshx.WordPress.RestRules.check(path) {
				case ValidPath(names): names;
				case InvalidPath(reason): return invalid("plugin route path " + reason);
			};
			final permission = decodePermission(field(routeFields, "permission"));
			for (group in groups) {
				if (StringTools.startsWith(group, prefix)) {
					return invalid("plugin route path " + path + " has a named group that starts with the option prefix " + prefix);
				}
			}
			var handler = decodeHandler(field(routeFields, "handler"), context, prefix);
			checkSettingParameters(handler.parameters, settings, "plugin route handler " + handler.identity());
			final pathParameters = [for (parameter in handler.parameters) if (!parameter.setting) parameter];
			for (parameter in pathParameters) {
				if (groups.indexOf(parameter.name) < 0) {
					return invalid("plugin route handler " + handler.identity() + " parameter " + parameter.name + " has no named group in " + path);
				}
			}
			if (pathParameters.length != groups.length) {
				return invalid("plugin route path " + path + " has a named group that handler " + handler.identity() + " does not accept");
			}
			final previous = handlers.get(handler.identity());
			if (previous == null) {
				final adapterMethod = handler.methodName.toLowerCase();
				if (adapterMethods.exists(adapterMethod)) {
					return invalid("a plugin route handler shares one PHP adapter method name with another callback");
				}
				adapterMethods.set(adapterMethod, handler.identity());
				handlers.set(handler.identity(), handler);
			} else {
				if (!sameHandler(previous, handler)) {
					return invalid("one plugin route handler has two different signatures");
				}
				handler = previous;
			}
			switch permission {
				case RouteCapability(capability):
					final method = wordpresshx.WordPress.RestRules.permissionMethod(capability);
					final owner = adapterMethods.get(method);
					if (owner != null && owner != method) {
						return invalid("a plugin callback shares the PHP adapter method name of a generated permission check");
					}
					adapterMethods.set(method, method);
				case RoutePublic:
			}
			final registration = wordpresshx.WordPress.RestRules.routeKey(namespace, path);
			if (registrations.exists(registration)) {
				return invalid("plugin REST route is duplicated");
			}
			registrations.set(registration, true);
			routes.push(new PluginRoute(namespace, path, groups, permission, handler));
		}
		return routes;
	}

	static function decodePermission(value:JsonValue):PluginRoutePermission {
		final permissionFields = objectFields(value, "plugin route permission");
		return switch text(permissionFields, "kind") {
			case "public":
				exact(permissionFields, ["kind"]);
				RoutePublic;
			case "capability":
				exact(permissionFields, ["capability", "kind"]);
				final capability = text(permissionFields, "capability");
				if (!wordpresshx.WordPress.RestRules.validCapability(capability)) {
					invalid("plugin route capability is outside the WordPress capability alphabet");
				}
				RouteCapability(capability);
			case _:
				invalid("plugin route permission must be public or capability");
		};
	}

	static function decodeHandler(value:JsonValue, context:ProjectContext, prefix:String):PluginRouteHandler {
		final values = objectFields(value, "plugin route handler");
		exact(values, [
			"className",
			"endColumn",
			"endLine",
			"methodName",
			"parameters",
			"response",
			"sourcePath",
			"startColumn",
			"startLine"
		]);
		final className = text(values, "className");
		final methodName = text(values, "methodName");
		if (!HAXE_TYPE.match(className)
			|| !HAXE_FIELD.match(methodName)
			|| StringTools.startsWith(methodName, "__")
			|| RESERVED_ADAPTER_METHODS.indexOf(methodName.toLowerCase()) >= 0) {
			return invalid("plugin route handler is not a closed Haxe static method identity");
		}
		final parameters = typedList(field(values, "parameters"), "plugin route handler parameter", prefix);
		for (parameter in parameters) {
			if (PHP_SUPERGLOBALS.indexOf(parameter.name) >= 0
				|| wordpresshx.WordPress.RestRules.RESERVED_PARAMETERS.indexOf(parameter.name) >= 0) {
				invalid("plugin route handler parameter name is reserved in the generated PHP adapter");
			}
			if (!parameter.setting && parameter.type != HookInt && parameter.type != HookString) {
				invalid("plugin route handler parameter must be Int or String");
			}
		}
		final response = typedList(field(values, "response"), "plugin route handler response field");
		if (response.length == 0) {
			return invalid("plugin route handler response record has no fields");
		}
		for (responseField in response) {
			if (responseField.type == HookVoid || responseField.type == HookMarkup) {
				invalid("plugin route handler response field cannot be Void or ServerMarkup");
			}
		}
		if (StringTools.startsWith(className, PluginMarkupCompiler.packageName(context) + ".")) {
			invalid("plugin route handler " + className + "." + methodName + " is in the markup package, which reflaxe.php compiles");
		}
		final sourcePath = text(values, "sourcePath");
		if (!validSourcePath(sourcePath) || !belongsToSourceRoot(sourcePath, context.bootstrap.sourceRoots)) {
			return invalid("plugin route handler must belong to a project source root");
		}
		final startLine = positive(values, "startLine");
		final startColumn = positive(values, "startColumn");
		final endLine = positive(values, "endLine");
		final endColumn = positive(values, "endColumn");
		if (endLine < startLine || (endLine == startLine && endColumn < startColumn)) {
			return invalid("plugin route handler source range is reversed");
		}
		return new PluginRouteHandler(className, methodName, parameters, response, sourcePath, startLine, startColumn, endLine, endColumn);
	}

	/**
		A list of uniquely named Haxe identifiers with native value types; with
		an option prefix, a name that starts with it marks a setting parameter.
	**/
	static function typedList(value:JsonValue, label:String, ?prefix:String):Array<PluginHookParameter> {
		final items = switch value {
			case ArrayValue(items): items;
			case _: return invalid(label + "s must be an array");
		};
		final names = new Map<String, Bool>();
		return [
			for (item in items) {
				final itemFields = objectFields(item, label);
				exact(itemFields, ["name", "type"]);
				final name = text(itemFields, "name");
				if (!HAXE_FIELD.match(name) || names.exists(name)) {
					invalid(label + " name is not a unique Haxe identifier");
				}
				names.set(name, true);
				new PluginHookParameter(name, valueType(text(itemFields, "type")), prefix != null && StringTools.startsWith(name, prefix));
			}
		];
	}

	static function sameHandler(left:PluginRouteHandler, right:PluginRouteHandler):Bool {
		return sameList(left.parameters, right.parameters) && sameList(left.response, right.response);
	}

	static function sameList(left:Array<PluginHookParameter>, right:Array<PluginHookParameter>):Bool {
		if (left.length != right.length) {
			return false;
		}
		for (index in 0...left.length) {
			if (left[index].name != right[index].name || left[index].type != right[index].type) {
				return false;
			}
		}
		return true;
	}

	static function checkContract(kind:WordPressHookKind, hookName:String, callback:PluginHookCallback):Void {
		var contract:Null<wordpresshx.WordPress.HookContractRow> = null;
		for (row in CONTRACTS) {
			if (row.name == hookName) {
				contract = row;
			}
		}
		if (contract == null) {
			invalid("plugin hook " + hookName + " is not a reviewed WordPress hook contract");
			return;
		}
		final expectedKind = switch kind {
			case Action: "action";
			case Filter: "filter";
		};
		if (contract.kind != expectedKind) {
			invalid("plugin hook " + hookName + " is a WordPress " + contract.kind + ", not a " + expectedKind);
		}
		// Setting parameters, after the hook's arguments, come from the options.
		final arguments = [for (parameter in callback.parameters) if (!parameter.setting) parameter];
		if (arguments.length > contract.parameters.length || (kind == Filter && arguments.length == 0)) {
			invalid("plugin hook callback " + callback.identity() + " does not accept a valid argument prefix of " + hookName);
		}
		for (index in 0...arguments.length) {
			if (arguments[index].type != valueType(contract.parameters[index])) {
				invalid("plugin hook callback " + callback.identity() + " parameter " + arguments[index].name + " does not match " + hookName);
			}
		}
		// A markup-package filter returns ServerMarkup where WordPress filters a String.
		final markupForString = callback.returnType == HookMarkup && kind == Filter && contract.result == "String";
		if (!markupForString && callback.returnType != valueType(contract.result)) {
			invalid("plugin hook callback " + callback.identity() + " return type does not match " + hookName);
		}
	}

	static function decodeCallback(value:JsonValue, context:ProjectContext, prefix:String):PluginHookCallback {
		final values = objectFields(value, "plugin hook callback");
		exact(values, [
			"className",
			"endColumn",
			"endLine",
			"methodName",
			"parameters",
			"returnType",
			"sourcePath",
			"startColumn",
			"startLine"
		]);
		final className = text(values, "className");
		final methodName = text(values, "methodName");
		if (!HAXE_TYPE.match(className)
			|| !HAXE_FIELD.match(methodName)
			|| StringTools.startsWith(methodName, "__")
			|| RESERVED_ADAPTER_METHODS.indexOf(methodName.toLowerCase()) >= 0) {
			return invalid("plugin hook callback is not a closed Haxe static method identity");
		}
		final parameters = switch field(values, "parameters") {
			case ArrayValue(items):
				[
					for (item in items) {
						final parameterFields = objectFields(item, "plugin hook callback parameter");
						exact(parameterFields, ["name", "type"]);
						final name = text(parameterFields, "name");
						// PHP refuses `$this` and the superglobals as parameter names.
						if (!HAXE_FIELD.match(name) || name == "this" || PHP_SUPERGLOBALS.indexOf(name) >= 0) {
							invalid("plugin hook callback parameter name is not a Haxe identifier PHP accepts");
						}
						final type = valueType(text(parameterFields, "type"));
						if (type == HookVoid || type == HookMarkup) {
							invalid("plugin hook callback parameter cannot be Void or ServerMarkup");
						}
						new PluginHookParameter(name, type, StringTools.startsWith(name, prefix));
					}
				];
			case _: return invalid("plugin hook callback parameters must be an array");
		};
		final returnType = valueType(text(values, "returnType"));
		// The markup package is the only code reflaxe.php compiles with server HXX,
		// so ServerMarkup comes from there and nothing else does.
		if ((returnType == HookMarkup) != StringTools.startsWith(className, PluginMarkupCompiler.packageName(context) + ".")) {
			return invalid("plugin hook callback "
				+ className
				+ "."
				+ methodName
				+ " must return ServerMarkup exactly when it is in the markup package");
		}
		final sourcePath = text(values, "sourcePath");
		if (!validSourcePath(sourcePath) || !belongsToSourceRoot(sourcePath, context.bootstrap.sourceRoots)) {
			return invalid("plugin hook callback must belong to a project source root");
		}
		final startLine = positive(values, "startLine");
		final startColumn = positive(values, "startColumn");
		final endLine = positive(values, "endLine");
		final endColumn = positive(values, "endColumn");
		if (endLine < startLine || (endLine == startLine && endColumn < startColumn)) {
			return invalid("plugin hook callback source range is reversed");
		}
		return new PluginHookCallback(className, methodName, parameters, returnType, sourcePath, startLine, startColumn, endLine, endColumn);
	}

	static function valueType(name:String):PluginHookValue {
		return switch name {
			case "String": HookString;
			case "Int": HookInt;
			case "Bool": HookBool;
			case "Void": HookVoid;
			case "ServerMarkup": HookMarkup;
			case _: invalid("plugin hook callback type is outside the native adapter types");
		};
	}

	static function sameSignature(left:PluginHookCallback, right:PluginHookCallback):Bool {
		if (left.returnType != right.returnType || left.parameters.length != right.parameters.length) {
			return false;
		}
		for (index in 0...left.parameters.length) {
			if (left.parameters[index].name != right.parameters[index].name
				|| left.parameters[index].type != right.parameters[index].type) {
				return false;
			}
		}
		return true;
	}

	static function objectFields(value:JsonValue, label:String):Array<JsonField> {
		return switch value {
			case ObjectValue(values): values;
			case _: invalid(label + " must be an object");
		};
	}

	static function signedInteger(fields:Array<JsonField>, name:String):Int {
		return switch field(fields, name) {
			case NumberValue(source):
				if (!SIGNED_INTEGER.match(source) || source.length > 11) {
					invalid("plugin compiler plan " + name + " must be a signed integer");
				}
				final magnitude = Std.parseFloat(source);
				final value = Std.parseInt(source);
				if (value == null || magnitude > 2147483647.0 || magnitude < -2147483648.0) {
					invalid("plugin compiler plan " + name + " is outside the Haxe Int range");
				}
				value;
			case _: invalid("plugin compiler plan " + name + " must be an integer");
		};
	}

	static function validSourcePath(value:String):Bool {
		return SOURCE_PATH.match(value) && !StringTools.startsWith(value, "/") && value.split("/").indexOf("..") < 0;
	}

	static function belongsToSourceRoot(value:String, roots:Array<String>):Bool {
		for (root in roots) {
			if (value == root || StringTools.startsWith(value, root + "/")) {
				return true;
			}
		}
		return false;
	}

	public static function configuredProjectId(context:ProjectContext):String {
		final source = context.bootstrap.configBytes.toString("utf8");
		final value = JsonParser.parse(source);
		final fields = switch value {
			case ObjectValue(values): values;
			case _: return invalid("project bootstrap must be an object");
		};
		return text(fields, "projectId");
	}

	static function exact(fields:Array<JsonField>, expected:Array<String>):Void {
		final actual = [for (field in fields) field.name];
		actual.sort(compareText);
		final wanted = expected.copy();
		wanted.sort(compareText);
		if (actual.join("\n") != wanted.join("\n")) {
			invalid("plugin compiler plan fields differ from the closed schema");
		}
	}

	static function text(fields:Array<JsonField>, name:String):String {
		return switch field(fields, name) {
			case StringValue(value): value;
			case _: invalid("plugin compiler plan " + name + " must be a string");
		};
	}

	static function positive(fields:Array<JsonField>, name:String):Int {
		return switch field(fields, name) {
			case NumberValue(source):
				if (!~/^[1-9][0-9]*$/.match(source)) {
					invalid("plugin compiler plan " + name + " must be positive");
				}
				final value = Std.parseInt(source);
				if (value == null || value < 1) {
					invalid("plugin compiler plan " + name + " is outside the supported range");
				}
				value;
			case _: invalid("plugin compiler plan " + name + " must be an integer");
		};
	}

	static function field(fields:Array<JsonField>, name:String):JsonValue {
		for (field in fields) {
			if (field.name == name) {
				return field.value;
			}
		}
		return invalid("plugin compiler plan is missing " + name);
	}

	static function header(value:String, label:String):String {
		if (value.length == 0 || StringTools.trim(value) != value || value.indexOf("*/") >= 0) {
			return invalid("plugin " + label + " is not a safe header value");
		}
		for (index in 0...value.length) {
			final code = value.charCodeAt(index);
			if (code < 0x20 || code > 0x7e) {
				return invalid("plugin " + label + " must use printable ASCII in the current profile");
			}
		}
		return value;
	}

	static function expect(actual:String, expected:String, label:String):Void {
		if (actual != expected) {
			invalid(label + " differs from the authenticated project");
		}
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}

	static function invalid<T>(message:String):T {
		throw new CliFailure("WPHX3301", message, 6, "haxe-typing-and-plan", null, [
			"Keep one WordPress.plugin declaration with literal typed options, then rebuild."
		]);
	}
}
