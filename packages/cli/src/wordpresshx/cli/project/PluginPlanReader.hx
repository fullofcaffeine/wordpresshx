package wordpresshx.cli.project;

import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonParser.JsonParseError;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanCodec;
import wordpresshx.plan.PluginPlanRules;

using wordpresshx.cli.project.PluginPlanTools;

/**
	Read the plan that the `WordPress.plugin` macro wrote. `PluginPlanCodec`
	decodes its shape. A project macro can rewrite the file after the macro
	wrote it, so the plan is a trust boundary: this then checks every value
	again, with the rules the macro used (`PluginPlanRules`,
	`PhpTargetRules`, the reviewed hook contracts, and the rules for declared
	ones), before any PHP is emitted from it.
**/
class PluginPlanReader {
	/** The reviewed contracts, expanded at compile time from the same `Hooks` declarations the macro uses. */
	static final CONTRACTS:Array<wordpresshx.WordPress.HookContractRow> = wordpresshx.WordPress.Hooks.contracts();

	public static function decode(source:String, context:ProjectContext):PluginPlan {
		final plan = try {
			PluginPlanCodec.read(planJson(JsonParser.parse(source)));
		} catch (error:JsonParseError) {
			invalid("plugin compiler plan is malformed: " + error.message);
		} catch (error:PlanCodecError) {
			invalid(error.message);
		};
		check(plan, context);
		return plan;
	}

	/** A closed JSON value as the plan codec reads it. */
	public static function planJson(value:JsonValue):PlanJson {
		return switch value {
			case NullValue: PlanNull;
			case BoolValue(value): PlanBool(value);
			case NumberValue(source): PlanNumber(source);
			case StringValue(value): PlanString(value);
			case ArrayValue(values): PlanArray([for (item in values) planJson(item)]);
			case ObjectValue(fields): PlanObject([for (field in fields) {name: field.name, value: planJson(field.value)}]);
		};
	}

	public static function configuredProjectId(context:ProjectContext):String {
		return switch JsonParser.parse(context.bootstrap.configBytes.toString("utf8")) {
			case ObjectValue(fields):
				switch Lambda.find(fields, field -> field.name == "projectId") {
					case null: invalid("plugin compiler plan is missing projectId");
					case {value: StringValue(projectId)}: projectId;
					case _: invalid("plugin compiler plan projectId must be a string");
				}
			case _: invalid("project bootstrap must be an object");
		};
	}

	/** Check the plan's values in the order its sections depend on each other. */
	static function check(plan:PluginPlan, context:ProjectContext):Void {
		expect(plan.slug, configuredProjectId(context), "plugin plan identity");
		if (!PluginPlanRules.validSlug(plan.slug)) {
			invalid("plugin plan slug is outside the WordPress policy");
		}
		expect(plan.profile, context.profileId(), "plugin plan profile");
		expect(plan.profile, "wp70-release", "plugin producer profile");
		header(plan.name, "name");
		header(plan.description, "description");
		header(plan.version, "version");
		if (!PluginPlanRules.validVersion(plan.version)) {
			invalid("plugin version is not an exact semantic version");
		}
		header(plan.author, "author");
		header(plan.license, "license");
		if (plan.updateUri != PluginPlanRules.NO_UPDATE_URI && !PluginPlanRules.validUpdateUri(plan.updateUri)) {
			invalid("plugin updateUri is neither false nor an https URI with a host");
		}
		if (!PhpTargetRules.validNamespace(plan.php.namespace)) {
			invalid("plugin namespace is not a relative PHP namespace, or has a word that PHP reserves");
		}
		if (!PluginPlanRules.validSourcePath(plan.location.path)) {
			invalid("plugin source path is not project-relative");
		}
		// WordPress.plugin is declared in the entry point class, which the plan check compiles.
		final entryModule = PluginMacroRuntime.entryPoint(context).split(".").join("/") + ".hx";
		if (!Lambda.exists(context.bootstrap.sourceRoots, root -> plan.location.path == root + "/" + entryModule)) {
			invalid("plugin source path is not the configured entry point");
		}
		forward(plan.location, "plugin");
		if (Lambda.exists(plan.externPhp, path -> !PluginPlanRules.validExternPhpPath(path))) {
			invalid("plugin externPhp has an entry that is not the path of a .php file");
		}
		// Settings first: hook callbacks, route handlers, and render functions may take settings classes as parameters.
		final signatures = new Map<String, PluginHookCallback>();
		checkSettingsPages(plan, context, signatures);
		checkPostTypes(plan, context, signatures);
		checkTaxonomies(plan, context);
		final classes = [for (page in plan.settingsPages) page.className => true];
		checkHookContracts(plan);
		checkHooks(plan, context, signatures, classes);
		checkLifecycle(plan, context, signatures, classes);
		checkNotices(plan, context, signatures, classes);
		checkAdminPages(plan, context, signatures, classes);
		checkRoutes(plan, context, classes);
		checkAdapterNames(plan);
		checkBlocks(plan, context, classes);
		checkEditor(plan, context);
	}

	/**
		Recheck what `SettingsPage.of` derived: one page per settings class,
		outside the markup package, with the slug its position and class
		name give it; the reviewed capability; display text WordPress prints
		as HTML; for each setting a camelCase field, the option its field
		gives (or a prefixed one that `@:option` named), unique across the
		plugin; and `(value:T) -> T` sanitize callbacks with T the setting's
		type. An intro takes exactly its page's settings class.
	**/
	static function checkSettingsPages(plan:PluginPlan, context:ProjectContext, signatures:Map<String, PluginHookCallback>):Void {
		final prefix = PluginPlanRules.optionPrefix(plan.slug);
		final classes = new Map<String, Bool>();
		final slugs = new Map<String, Bool>();
		final titles = new Map<String, Bool>();
		final options = new Map<String, Bool>();
		for (index in 0...plan.settingsPages.length) {
			final page = plan.settingsPages[index];
			if (!PluginPlanRules.haxeTypePath(page.className) || classes.exists(page.className)) {
				invalid("plugin settings page class " + page.className + " is not a unique Haxe type path");
			}
			classes.set(page.className, true);
			if (StringTools.startsWith(page.className, PluginMarkupCompiler.packageName(context) + ".")) {
				invalid("plugin settings class " + page.className + " is in the markup package, which reflaxe.php compiles");
			}
			if (page.slug != PluginPlanRules.settingsPageSlug(plan.slug, page.className, index == 0)
				|| !PluginPlanRules.validSlug(page.slug)) {
				invalid("plugin settings page slug " + page.slug + " is not the one its position and settings class give it");
			}
			if (PluginPlanRules.coreSettingsGroups().indexOf(page.slug) >= 0) {
				invalid("plugin settings page slug is a WordPress settings group");
			}
			if (slugs.exists(page.slug)) {
				invalid("plugin settings page slug is duplicated");
			}
			slugs.set(page.slug, true);
			if (PluginPlanRules.SETTINGS_CAPABILITIES.indexOf(page.capability) < 0) {
				invalid("plugin settings page capability is not a reviewed WordPress capability");
			}
			displayText(page.title, "title");
			if (page.menuTitle != page.title || titles.exists(page.title)) {
				invalid("plugin settings page menu title must be its title, and titles must differ");
			}
			titles.set(page.title, true);
			sourceRange(page.location, context, "plugin settings page");
			if (page.settings.length == 0) {
				invalid("plugin settings page settings must be a non-empty array");
			}
			final fields = new Map<String, Bool>();
			for (setting in page.settings) {
				if (!PluginPlanRules.validSettingField(setting.field) || fields.exists(setting.field)) {
					invalid("plugin setting field " + setting.field + " is not a unique camelCase name of letters");
				}
				fields.set(setting.field, true);
				if (!PluginPlanRules.validOptionName(setting.name, prefix)) {
					invalid("plugin setting name must be a lowercase option name that starts with the plugin slug");
				}
				if (!setting.namedOption && setting.name != PluginPlanRules.settingOptionName(plan.slug, setting.field)) {
					invalid("plugin setting " + setting.name + " is not the option its field " + setting.field + " gives");
				}
				if (options.exists(setting.name)) {
					invalid("plugin setting name is duplicated");
				}
				if (PluginPlanRules.coreOption(setting.name)) {
					invalid("plugin setting name " + setting.name + " is an option WordPress itself uses");
				}
				switch setting.kind {
					case TextSetting(text) if (!PluginPlanRules.printableAscii(text)):
						invalid("plugin setting default must use printable ASCII in the current profile");
					case _:
				}
				options.set(setting.name, true);
				displayText(setting.label, "setting label");
				final sanitize = setting.sanitize;
				if (sanitize != null) {
					checkCallback(sanitize, context, signatures);
					final type = PluginPlanRules.settingValue(setting.kind);
					if (sanitize.parameters.length != 1 || sanitize.settings.length != 0 || sanitize.parameters[0].type != type || sanitize.returnType != type) {
						invalid("plugin setting sanitize callback " + sanitize.identity() + " must accept and return the setting type");
					}
				}
				sourceRange(setting.location, context, "plugin setting");
			}
			final intro = page.intro;
			if (intro != null) {
				checkCallback(intro, context, signatures);
				if (intro.returnType != HookMarkup
					|| intro.parameters.length != 0
					|| intro.settings.length != 1
					|| intro.settings[0].className != page.className) {
					invalid("plugin settings page intro " + intro.identity() + " must return ServerMarkup and take exactly the page's settings class");
				}
			}
			final loader = page.introLoader;
			if (loader != null) {
				if (intro == null) {
					invalid("plugin settings page " + page.slug + " has a loader but no intro");
				}
				if (loader.attributesName != null || Lambda.exists(loader.settings, setting -> setting.className != page.className)) {
					invalid("plugin settings page " + page.slug + " intro loader " + loader.identity()
						+ " takes something other than the page's settings class");
				}
				checkLoader(loader, context, [intro.settings[0].name], "plugin settings page " + page.slug + " intro loader");
			}
		}
	}

	/**
		Recheck a loader as the macro checked it: a closed Haxe method
		identity outside the markup package, parameter names PHP accepts, a
		result that markup can take (`PluginPlanRules.markupValue`), with
		records the shared response rules admit, and the name of the markup
		function's parameter that takes it, which differs from the names in
		`taken` (the attributes record or the page's settings object). The
		private compile checks the loader's real signature and result, and
		the reflaxe.php compile checks the markup function's parameter.
	**/
	static function checkLoader(loader:PluginLoader, context:ProjectContext, taken:Array<String>, label:String, ?blockContext:PluginBlockContext):Void {
		if (!PluginPlanRules.haxeTypePath(loader.className)
			|| !PluginPlanRules.haxeIdentifier(loader.methodName)
			|| PhpTargetRules.reservedAdapterMethod(loader.methodName)
			|| StringTools.startsWith(loader.className, PluginMarkupCompiler.packageName(context) + ".")) {
			invalid(label + " is not a closed Haxe static method identity outside the markup package");
		}
		final attributesName = loader.attributesName;
		final names = attributesName == null ? [] : [attributesName];
		if (loader.contextName != null) {
			if (blockContext == null || attributesName == null || loader.contextName == attributesName) {
				invalid(label + " context requires a declared block context and a distinct attributes parameter first");
			}
			names.push(loader.contextName);
		}
		for (name in names.concat([for (setting in loader.settings) setting.name])) {
			if (!PluginPlanRules.haxeIdentifier(name) || !PhpTargetRules.acceptsParameter(name)) {
				invalid(label + " parameter name is not a Haxe identifier PHP accepts");
			}
		}
		checkSettingsParameters([for (name in names) {name: name, type: HookString}], loader.settings, [
			for (setting in loader.settings)
				setting.className => true
		], label);
		checkResponse(loader.result);
		final refused = PluginPlanRules.markupValue(loader.result);
		if (refused != null) {
			invalid(label + " result cannot reach markup: " + refused);
		}
		if (!PluginPlanRules.haxeIdentifier(loader.parameter)
			|| !PhpTargetRules.acceptsParameter(loader.parameter)
			|| taken.indexOf(loader.parameter) >= 0) {
			invalid(label + " result parameter name is not a unique Haxe identifier PHP accepts");
		}
		sourceRange(loader.location, context, label);
	}

	/**
		Recheck what `Hook.declareAction` and `Hook.declareFilter` checked: a
		name in the hook name alphabet that may be declared and has no reviewed
		contract, one contract per hook, uniquely named String, Int, Bool, or
		WP_Post arguments, and a filtered value first, which is no post. The macro records exactly the
		contracts of the registered hooks, in first-registration order, so the
		list must be that. The registrations are checked against them next.
	**/
	static function checkHookContracts(plan:PluginPlan):Void {
		final names = new Map<String, Bool>();
		for (contract in plan.hookContracts) {
			if (!PluginPlanRules.validHookName(contract.hookName)) {
				invalid("plugin hook contract name is outside the hook name alphabet");
			}
			if (PluginPlanRules.UNDECLARABLE_HOOKS.indexOf(contract.hookName) >= 0) {
				invalid("plugin hook contract " + contract.hookName + " names a hook that the adapter's _doing_it_wrong() report fires");
			}
			if (reviewedContract(contract.hookName) != null) {
				invalid("plugin hook contract " + contract.hookName + " replaces the reviewed WordPress contract");
			}
			if (names.exists(contract.hookName)) {
				invalid("plugin hook contract " + contract.hookName + " is declared twice");
			}
			names.set(contract.hookName, true);
			final contractNames = new Map<String, Bool>();
			for (parameter in contract.parameters) {
				if (!PluginPlanRules.haxeIdentifier(parameter.name) || contractNames.exists(parameter.name)) {
					invalid("plugin hook contract parameter name is not a unique Haxe identifier");
				}
				contractNames.set(parameter.name, true);
			}
			if (PluginPlanRules.laidOut(contract.parameters)) {
				checkSavedContract(plan, contract);
			}
			if (contract.kind == Filter && contract.parameters.length == 0) {
				invalid("plugin hook contract " + contract.hookName + " is a filter without the filtered value");
			}
			if (contract.kind == Filter && contract.parameters[0].type == ContractPost) {
				invalid("plugin hook contract " + contract.hookName + " filters a WP_Post, which no callback can return");
			}
		}
		// A registration of PostTypes.afterSave has no contract here: its arguments are AFTER_SAVE_HOOK_ARGUMENTS.
		final registered:Array<String> = [];
		for (hook in plan.hooks) {
			if (hook.postType == null && reviewedContract(hook.hookName) == null && registered.indexOf(hook.hookName) < 0) {
				registered.push(hook.hookName);
			}
		}
		for (contract in plan.hookContracts) {
			if (registered.indexOf(contract.hookName) < 0) {
				invalid("plugin hook contract " + contract.hookName + " has no registration");
			}
		}
		if ([for (contract in plan.hookContracts) contract.hookName].join("\x00") != [for (name in registered) if (names.exists(name)) name].join("\x00")) {
			invalid("plugin hook contracts are not in first-registration order");
		}
	}

	/**
		A contract that holds an argument no callback takes as it is passed
		is one of `PostTypes.saved` or `PostTypes.restSaved`, whose arguments
		the adapter receives in places that WordPress fixes: exactly
		`PluginPlanRules.SAVED_HOOK_ARGUMENTS` on `save_post_<type>`, or
		`PluginPlanRules.REST_SAVED_HOOK_ARGUMENTS` on
		`rest_after_insert_<type>`, for a post type of the plugin, `post` or
		`page`.
	**/
	static function checkSavedContract(plan:PluginPlan, contract:PluginHookContract):Void {
		final shapes = [
			{prefix: PluginPlanRules.SAVED_HOOK_PREFIX, arguments: PluginPlanRules.SAVED_HOOK_ARGUMENTS},
			{prefix: PluginPlanRules.REST_SAVED_HOOK_PREFIX, arguments: PluginPlanRules.REST_SAVED_HOOK_ARGUMENTS}
		];
		final shape = Lambda.find(shapes, shape -> StringTools.startsWith(contract.hookName, shape.prefix));
		final shown = (arguments:Array<PluginContractParameter>) -> [for (parameter in arguments) parameter.name + ":" + parameter.type].join(",");
		if (shape == null || contract.kind != Action || shown(contract.parameters) != shown(shape.arguments)) {
			invalid("plugin hook contract " + contract.hookName + " passes an argument that no callback takes, but is not the contract of a saved post");
			return;
		}
		final postType = contract.hookName.substr(shape.prefix.length);
		if (PluginPlanRules.CORE_POST_TYPE_REFERENCES.indexOf(postType) < 0
			&& !Lambda.exists(plan.postTypes, declared -> declared.name == postType)) {
			invalid("plugin hook contract " + contract.hookName + " is the contract of a saved post of " + postType
				+ ", which is not a post type of the plugin, post or page");
		}
		if (shape.prefix == PluginPlanRules.REST_SAVED_HOOK_PREFIX
			&& Lambda.exists(plan.postTypes, declared -> declared.name == postType && declared.hiddenFromVisitors)) {
			invalid("plugin hook contract " + contract.hookName + " is for a REST save of a post type that is not in the REST API");
		}
	}

	static function reviewedContract(hookName:String):Null<wordpresshx.WordPress.HookContractRow> {
		for (row in CONTRACTS) {
			if (row.name == hookName) {
				return row;
			}
		}
		return null;
	}

	/** Recheck each registration against its reviewed or declared contract and the adapter naming rules. */
	static function checkHooks(plan:PluginPlan, context:ProjectContext, signatures:Map<String, PluginHookCallback>, classes:Map<String, Bool>):Void {
		final adapterMethods = new Map<String, String>();
		final registrations = new Map<String, Bool>();
		final adapterArguments = new Map<String, String>();
		for (hook in plan.hooks) {
			if (!PluginPlanRules.validHookName(hook.hookName)) {
				invalid("plugin hook name is outside the reviewed hook contract alphabet");
			}
			final callback = hook.callback;
			checkCallback(callback, context, signatures);
			checkSettingsParameters(callback.parameters, callback.settings, classes, "plugin hook callback " + callback.identity());
			final adapterMethod = PhpTargetRules.adapterMethodKey(callback.methodName);
			final adapterOwner = adapterMethods.get(adapterMethod);
			if (adapterOwner != null && adapterOwner != callback.identity()) {
				invalid("two plugin hook callbacks share one PHP adapter method name");
			}
			adapterMethods.set(adapterMethod, callback.identity());
			checkContract(plan, hook.kind, hook.hookName, hook.postType, callback);
			// One adapter serves every registration of a callback, so each of its hooks must pass its parameters from the same
			// places, and for the posts of the same post type on PostTypes.afterSave, whose adapter checks it.
			final arguments = [
				for (argument in plan.hookArguments(hook.hookName, hook.postType, callback))
					argument.name + ":" + argument.type
			].join(",") + (hook.postType == null ? "" : " of " + hook.postType);
			final seen = adapterArguments.get(callback.identity());
			if (seen != null && seen != arguments) {
				invalid("plugin hook callback " + callback.identity() + " is registered on hooks that pass its parameters from different places");
			}
			adapterArguments.set(callback.identity(), arguments);
			final registration = hook.hookName + "\x00" + hook.priority + "\x00" + callback.identity();
			if (registrations.exists(registration)) {
				invalid("plugin hook registration is duplicated");
			}
			registrations.set(registration, true);
		}
	}

	/**
		Recheck the lifecycle callbacks: each a closed method identity of the
		private runtime, outside the markup and editor packages, that returns
		Void. WordPress passes an activation or deactivation callback one
		Bool, which it may take, followed by settings objects; uninstall.php
		passes an uninstall callback nothing. Keeping the data on uninstall
		needs settings to keep.
	**/
	static function checkLifecycle(plan:PluginPlan, context:ProjectContext, signatures:Map<String, PluginHookCallback>, classes:Map<String, Bool>):Void {
		final lifecycle = plan.lifecycle;
		final entryParts = PluginMacroRuntime.entryPoint(context).split(".");
		entryParts.pop();
		final editorPackage = entryParts.concat(["editor"]).join(".") + ".";
		// A lifecycle callback shares an adapter method only with a hook callback or lifecycle callback of the same identity.
		final adapterMethods = [
			for (hook in plan.hooks)
				PhpTargetRules.adapterMethodKey(hook.callback.methodName) => hook.callback.identity()
		];
		for (entry in [
			{callback: lifecycle.activate, label: "activation", takesBool: true},
			{callback: lifecycle.deactivate, label: "deactivation", takesBool: true},
			{callback: lifecycle.uninstall, label: "uninstall", takesBool: false}
		]) {
			final callback = entry.callback;
			if (callback == null) {
				continue;
			}
			final label = "plugin " + entry.label + " callback " + callback.identity();
			checkCallback(callback, context, signatures);
			if (callback.returnType != HookVoid) {
				invalid(label + " must return Void");
			}
			if (StringTools.startsWith(callback.className, editorPackage)) {
				invalid(label + " is in the editor package, which compiles to the browser");
			}
			final parameters = callback.parameters;
			if (!entry.takesBool && (parameters.length > 0 || callback.settings.length > 0)) {
				invalid(label + " takes parameters, but uninstall.php passes nothing");
			}
			if (parameters.length > 1 || (parameters.length == 1 && parameters[0].type != HookBool)) {
				invalid(label + " takes an argument other than the one Bool that WordPress passes");
			}
			checkSettingsParameters(parameters, callback.settings, classes, label);
			final adapterMethod = PhpTargetRules.adapterMethodKey(callback.methodName);
			final owner = adapterMethods.get(adapterMethod);
			if (owner != null && owner != callback.identity()) {
				invalid(label + " shares one PHP adapter method name with " + owner);
			}
			// The adapter of PostTypes.afterSave runs its method only with the WP_Post that wp_after_insert_post passes.
			if (plan.afterSavePostType(callback) != null) {
				invalid(label
					+ " is also a callback of PostTypes.afterSave, whose generated PHP runs it only with the post that "
					+ PluginPlanRules.AFTER_SAVE_HOOK
					+ " passes");
			}
			adapterMethods.set(adapterMethod, callback.identity());
		}
		if (lifecycle.keepDataOnUninstall && plan.settingsPages.length == 0) {
			invalid("plugin keeps its settings options on uninstall, but declares no settings");
		}
	}

	/**
		Recheck what `AdminNotice.of` checked: each message function a closed
		method identity outside the editor package, listed once, that returns
		ServerMarkup in the markup package and text elsewhere
		(`checkCallback`), takes no WordPress value and only settings classes
		of the plugin, each once; an HTML id that keeps the rules and differs
		from every other notice's, since WordPress prints it without escaping
		it; a capability that some users have and that WordPress checks
		without an object; and screens that are the Dashboard, the Plugins
		screen or a settings page of the plugin, each once. The private and
		reflaxe.php compiles check each function's real signature.
	**/
	static function checkNotices(plan:PluginPlan, context:ProjectContext, signatures:Map<String, PluginHookCallback>, classes:Map<String, Bool>):Void {
		final entryParts = PluginMacroRuntime.entryPoint(context).split(".");
		entryParts.pop();
		final editorPackage = entryParts.concat(["editor"]).join(".") + ".";
		final settingsScreens = [for (page in plan.settingsPages) PluginPlanRules.settingsScreen(page.slug)];
		final identities = new Map<String, Bool>();
		final ids = new Map<String, Bool>();
		for (notice in plan.notices) {
			final message = notice.message;
			final label = "plugin admin notice " + message.identity();
			checkCallback(message, context, signatures);
			if (message.returnType != HookString && message.returnType != HookMarkup) {
				invalid(label + " must return String or ServerMarkup");
			}
			if (message.parameters.length > 0) {
				invalid(label + " takes WordPress values, but a notice passes its message function only settings objects");
			}
			if (StringTools.startsWith(message.className, editorPackage)) {
				invalid(label + " is in the editor package, which compiles to the browser");
			}
			checkSettingsParameters([], message.settings, classes, label);
			if (identities.exists(message.identity())) {
				invalid(label + " is listed twice");
			}
			identities.set(message.identity(), true);
			final id = PluginPlanRules.noticeId(plan.slug, message.methodName);
			if (!PluginPlanRules.validNoticeId(id) || ids.exists(id)) {
				invalid(label + " gives the HTML id " + id + ", which is not a unique id of lowercase words joined by hyphens");
			}
			ids.set(id, true);
			final capability = notice.capability;
			if (capability != null && (!RestRules.validCapability(capability) || RestRules.capabilityRefusal(capability) != null)) {
				invalid(label + " capability " + capability + " is not one that some users have and that WordPress checks without an object");
			}
			final screens = new Map<String, Bool>();
			for (screen in notice.screens) {
				if (PluginPlanRules.CORE_NOTICE_SCREENS.indexOf(screen) < 0 && settingsScreens.indexOf(screen) < 0) {
					invalid(label + " screen " + screen + " is not the Dashboard, the Plugins screen or a settings page of the plugin");
				}
				if (screens.exists(screen)) {
					invalid(label + " names the screen " + screen + " twice");
				}
				screens.set(screen, true);
			}
			sourceRange(notice.location, context, "plugin admin notice");
		}
	}

	/**
		Recheck what `AdminPage.of` checked: a body of the markup package that
		takes no WordPress value and settings classes of the plugin; the slug
		and action names that its class and each form class give, each once; a
		capability that some users have and that needs no object; display
		text; a loader; and for each action such a capability or none, a form
		class outside the markup package with uniquely named fields, each a
		String, Int, Bool or a post of a post type of the plugin, and a
		function that takes it first and returns an `ActionResult`. The
		capabilities, the post types and the nonce name reach the generated
		checks from here.
	**/
	static function checkAdminPages(plan:PluginPlan, context:ProjectContext, signatures:Map<String, PluginHookCallback>, classes:Map<String, Bool>):Void {
		final slugs = new Map<String, Bool>();
		final names = new Map<String, Bool>();
		for (page in plan.adminPages) {
			final label = "plugin admin page " + page.slug;
			checkCallback(page.body, context, signatures);
			if (page.body.returnType != HookMarkup || page.body.parameters.length > 0) {
				invalid(label + " body must return ServerMarkup and take no WordPress value");
			}
			checkSettingsParameters([], page.body.settings, classes, label + " body");
			if (page.slug != PluginPlanRules.classSlug(plan.slug, page.body.className)
				|| !PluginPlanRules.validSlug(page.slug)
				|| slugs.exists(page.slug)
				|| Lambda.exists(plan.settingsPages, settings -> settings.slug == page.slug)) {
				invalid(label + " does not have the one slug that its body's class name gives");
			}
			slugs.set(page.slug, true);
			displayText(page.title, "admin page title");
			checkAdminCapability(page.capability, label);
			final loader = page.loader;
			if (loader != null) {
				if (loader.attributesName != null) {
					invalid(label + " loader " + loader.identity() + " takes something other than settings classes");
				}
				checkLoader(loader, context, [for (setting in page.body.settings) setting.name], label + " loader");
				checkSettingsParameters([], loader.settings, classes, label + " loader");
			}
			for (action in page.actions) {
				final actionLabel = "plugin admin action " + action.name;
				if (action.name != PluginPlanRules.classSlug(plan.slug, action.form)
					|| !PluginPlanRules.validSlug(action.name)
					|| names.exists(action.name)) {
					invalid(actionLabel + " does not have the one name that its form class gives");
				}
				names.set(action.name, true);
				if (!PluginPlanRules.haxeTypePath(action.form)
					|| StringTools.startsWith(action.form, PluginMarkupCompiler.packageName(context) + ".")) {
					invalid(actionLabel + " form class is not a Haxe type path outside the markup package");
				}
				if (action.capability != null) {
					checkAdminCapability(action.capability, actionLabel);
				}
				final fields = new Map<String, Bool>();
				for (field in action.fields) {
					if (!PluginPlanRules.validFormField(field.name) || fields.exists(field.name)) {
						invalid(actionLabel + " field " + field.name + " is not a unique form field name");
					}
					fields.set(field.name, true);
					switch field.type {
						case FormPost(className) if (!Lambda.exists(plan.postTypes, postType -> postType.className == className)):
							invalid(actionLabel + " field " + field.name + " names " + className + ", which is not a post type class of the plugin");
						case FormPost(_) | FormValue(_):
					}
				}
				if (action.handler.attributesName == null
					|| RestRules.responseSignature(action.handler.result, false) != RestRules.responseSignature(PluginPlanRules.ACTION_RESULT, false)) {
					invalid(actionLabel + " function must take its form class and return an ActionResult");
				}
				checkLoader(action.handler, context, [], actionLabel);
				checkSettingsParameters([], action.handler.settings, classes, actionLabel);
			}
			sourceRange(page.location, context, "plugin admin page");
		}
	}

	static function checkAdminCapability(capability:String, label:String):Void {
		if (!RestRules.validCapability(capability) || RestRules.capabilityRefusal(capability) != null) {
			invalid(label + " capability " + capability + " is not one that some users have and that WordPress checks without an object");
		}
	}

	/**
		Recheck what the macro checked for the settings parameters of a hook
		callback, route handler, or render function: each names a settings
		class of the plugin, at most once, and no parameter name repeats.
	**/
	static function checkSettingsParameters(parameters:Array<PluginHookParameter>, settings:Array<PluginSettingsParameter>, classes:Map<String, Bool>,
			label:String):Void {
		final names = [for (parameter in parameters) parameter.name => true];
		final taken = new Map<String, Bool>();
		for (setting in settings) {
			if (!PluginPlanRules.haxeIdentifier(setting.name)
				|| !PhpTargetRules.acceptsParameter(setting.name)
				|| names.exists(setting.name)) {
				invalid(label + " settings parameter name is not a unique Haxe identifier PHP accepts");
			}
			names.set(setting.name, true);
			if (!classes.exists(setting.className)) {
				invalid(label + " parameter " + setting.name + " takes " + setting.className + ", which is not a settings class of the plugin");
			}
			if (taken.exists(setting.className)) {
				invalid(label + " takes the settings class " + setting.className + " twice");
			}
			taken.set(setting.className, true);
		}
	}

	/**
		Recheck each block as the macro checked it: a valid, unique name and
		directory, an attributes class, and for a dynamic block the fields of
		its attributes record (String, Int, or Bool) and a render function of
		the markup package that takes the record, then its context record and
		inner content when it takes them, and then settings classes. The
		editor compile's `block.json` attributes and `usesContext` must equal
		these fields (PluginEditorBuild), and the reflaxe.php compile checks
		the render function itself. A block's stylesheet must be a regular
		`.css` file in an asset root, and its view script function a member
		of the editor package.
	**/
	static function checkBlocks(plan:PluginPlan, context:ProjectContext, classes:Map<String, Bool>):Void {
		final names = new Map<String, Bool>();
		final directories = new Map<String, Bool>();
		final renders = new Map<String, Bool>();
		for (block in plan.blocks) {
			final label = "plugin block " + block.name;
			if (!PluginPlanRules.validBlockName(block.name) || names.exists(block.name)) {
				invalid("plugin block names an invalid or duplicated block");
			}
			names.set(block.name, true);
			final directory = block.name.substr(block.name.indexOf("/") + 1);
			if (directories.exists(directory)) {
				invalid(label + " shares its directory blocks/" + directory + " with another block");
			}
			directories.set(directory, true);
			if (!PluginPlanRules.haxeTypePath(block.attributes)) {
				invalid(label + " attributes class is not a Haxe type path");
			}
			sourceRange(block.location, context, label);
			final style = block.style;
			if (style != null) {
				checkStylesheet(style, context, label);
			}
			final viewScript = block.viewScript;
			if (viewScript != null
				&& (!PluginPlanRules.haxeTypePath(viewScript)
					|| !StringTools.startsWith(viewScript, PluginEditorBuild.editorPackage(context) + "."))) {
				invalid(label + " view script function is not a member of the editor package");
			}
			final render = block.render;
			final blockContext = block.context;
			if (render == null) {
				if (block.fields.length > 0 || blockContext != null) {
					invalid(label + " is static but records attribute fields or a context");
				}
				continue;
			}
			if ((blockContext == null) != (render.contextName == null)) {
				invalid(label + " context and its render function's context parameter differ");
			}
			if (blockContext != null) {
				if (!PluginPlanRules.haxeTypePath(blockContext.className) || blockContext.fields.length == 0) {
					invalid(label + " context class is not a Haxe type path with fields");
				}
				final contextNames = new Map<String, Bool>();
				final keys = new Map<String, Bool>();
				for (field in blockContext.fields) {
					if (!PluginPlanRules.haxeIdentifier(field.name) || contextNames.exists(field.name)) {
						invalid(label + " context field name is not a unique Haxe identifier");
					}
					contextNames.set(field.name, true);
					if (field.key != null) {
						if (!PluginPlanRules.validBlockName(field.key) || keys.exists(field.key)) {
							invalid(label + " context key is not a unique namespaced name");
						}
						keys.set(field.key, true);
					}
				}
			}
			if (block.fields.length == 0) {
				invalid(label + " is dynamic but records no attribute fields");
			}
			final fieldNames = new Map<String, Bool>();
			for (field in block.fields) {
				if (!PluginPlanRules.haxeIdentifier(field.name)
					|| fieldNames.exists(field.name)
					|| !PhpTargetRules.acceptsParameter(field.name)) {
					invalid(label + " attribute field name is not a unique Haxe identifier PHP accepts");
				}
				// The render adapter stores each attribute in a PHP variable of its name.
				if (PhpTargetRules.BLOCK_RENDER_VARIABLES.indexOf(field.name) >= 0) {
					invalid(label + " attribute field " + field.name + " is a variable of the generated PHP render adapter");
				}
				fieldNames.set(field.name, true);
				switch field.type {
					case HookString | HookInt | HookBool:
					case HookVoid | HookWpPost | HookMarkup:
						invalid(label + " attribute field " + field.name + " is not String, Int, or Bool");
				}
			}
			if (!PluginPlanRules.haxeTypePath(render.className)
				|| !PluginPlanRules.haxeIdentifier(render.methodName)
				|| !StringTools.startsWith(render.className, PluginMarkupCompiler.packageName(context) + ".")) {
				invalid(label + " render function is not a static method of the markup package");
			}
			if (!PluginPlanRules.haxeIdentifier(render.attributesName) || !PhpTargetRules.acceptsParameter(render.attributesName)) {
				invalid(label + " render attributes parameter name is not a Haxe identifier PHP accepts");
			}
			final leading:Array<PluginHookParameter> = [{name: render.attributesName, type: HookString}];
			for (name in [render.contextName, render.contentName]) {
				if (name == null) {
					continue;
				}
				if (!PluginPlanRules.haxeIdentifier(name)
					|| !PhpTargetRules.acceptsParameter(name)
					|| Lambda.exists(leading, taken -> taken.name == name)) {
					invalid(label + " render context or content parameter name is not a unique Haxe identifier PHP accepts");
				}
				leading.push({name: name, type: HookString});
			}
			sourceRange(render.location, context, label + " render function");
			final loader = render.loader;
			final loaded = loader == null ? [] : [{name: loader.parameter, type: HookString}];
			checkSettingsParameters(leading.concat(loaded), render.settings, classes, label + " render function");
			if (loader != null) {
				for (setting in loader.settings) {
					if (!classes.exists(setting.className)) {
						invalid(label
							+ " loader parameter "
							+ setting.name
							+ " takes "
							+ setting.className
							+ ", which is not a settings class of the plugin");
					}
				}
				if (loader.contextName != null && blockContext != null && classes.exists(blockContext.className)) {
					invalid(label + " loader must take a registered settings class as settings, not context");
				}
				checkLoader(loader, context, [for (value in leading) value.name], label + " loader", blockContext);
			}
			final method = PhpTargetRules.adapterMethodKey(PhpTargetRules.renderMethod(block.name));
			if (renders.exists(method)) {
				invalid(label + " render adapter has the PHP name of another block's render adapter");
			}
			renders.set(method, true);
		}
	}

	/**
		Recheck each `editor` entry as the macro checked it: a sidebar has a
		valid name that no other sidebar has; a store or an onLoad entry names
		a static member of the editor package, once; a meta panel names a post
		type of the plugin that has meta and uses the block editor (`editor`
		support, and not hidden from visitors), once, and no sidebar has its editor plugin name.
	**/
	static function checkEditor(plan:PluginPlan, context:ProjectContext):Void {
		final editor = PluginEditorBuild.editorPackage(context);
		final seen = new Map<String, Bool>();
		for (entry in plan.editor) {
			final label = "plugin editor entry " + entry.kind + " " + entry.name;
			final valid = switch entry.kind {
				case Sidebar: PluginPlanRules.validEditorPluginName(entry.name);
				case Store | OnLoad: PluginPlanRules.haxeTypePath(entry.name) && StringTools.startsWith(entry.name, editor + ".");
				case MetaPanel: Lambda.exists(plan.postTypes,
						postType -> postType.name == entry.name
							&& postType.meta.length > 0
							&& postType.supports.indexOf(SupportsEditor) >= 0
							&& !postType.hiddenFromVisitors);
			};
			if (!valid || seen.exists(entry.kind + " " + entry.name)) {
				invalid(label + " is invalid or listed twice");
			}
			seen.set(entry.kind + " " + entry.name, true);
			sourceRange(entry.location, context, label);
		}
		// A meta panel's editor plugin name, which its post type class gives, is no sidebar's.
		for (entry in plan.editor) {
			final postType = entry.kind == MetaPanel ? Lambda.find(plan.postTypes, candidate -> candidate.name == entry.name) : null;
			if (postType == null) {
				continue;
			}
			final simple = postType.className.substr(postType.className.lastIndexOf(".") + 1);
			final pluginName = PluginPlanRules.metaPanelPluginName(plan.slug, simple);
			if (seen.exists(Sidebar + " " + pluginName)) {
				invalid("plugin editor entry sidebar " + pluginName + " has the editor plugin name of the meta panel of " + postType.className);
			}
		}
	}

	/**
		No hook callback, route handler, or generated permission check may take
		the name of a method generated for a settings page or of a block's
		render adapter: they all become methods of one PHP adapter class,
		whose method names are case-insensitive.
	**/
	static function checkAdapterNames(plan:PluginPlan):Void {
		var generated = plan.settingsPages.length == 0 ? [] : PhpTargetRules.settingsRegistrationMethods();
		for (page in plan.settingsPages) {
			generated = generated.concat(PhpTargetRules.settingsPageMethods(page.slug, [for (setting in page.settings) setting.name],
				page.introLoader != null));
		}
		final taken = new Map<String, String>();
		for (hook in plan.hooks) {
			taken.set(PhpTargetRules.adapterMethodKey(hook.callback.methodName), "plugin hook callback " + hook.callback.identity());
		}
		for (callback in plan.lifecycleCallbacks()) {
			taken.set(PhpTargetRules.adapterMethodKey(callback.methodName), "plugin lifecycle callback " + callback.identity());
		}
		for (route in plan.routes) {
			taken.set(PhpTargetRules.adapterMethodKey(route.handler.methodName), "plugin route handler " + route.handler.identity());
			switch route.permission {
				case RouteCapability(capability):
					final method = PhpTargetRules.permissionMethod(capability);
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
		for (method in PhpTargetRules.abilityMethods(plan.routes)) {
			final owner = taken.get(method);
			if (owner != null) {
				invalid(owner + " has the name of a generated ability adapter method");
			}
		}
		var postTypeMethods = PhpTargetRules.contentRegistrationMethods(plan.postTypes.length > 0, plan.taxonomies.length > 0);
		for (postType in plan.postTypes) {
			postTypeMethods = postTypeMethods.concat(PhpTargetRules.postMetaMethods(postType.name, [for (meta in postType.meta) meta.field],
				Lambda.exists(postType.meta, meta -> meta.capability != null)));
		}
		for (method in postTypeMethods) {
			final owner = taken.get(method);
			if (owner != null) {
				invalid(owner + " has the name of a generated post type adapter method");
			}
		}
		for (notice in plan.notices) {
			final method = PhpTargetRules.noticeMethod(notice.message.methodName);
			final owner = taken.get(PhpTargetRules.adapterMethodKey(method));
			if (owner != null) {
				invalid(owner + " has the name of the admin notice method " + method);
			}
		}
		for (method in PhpTargetRules.adminPageMethods([
			for (page in plan.adminPages)
				{slug: page.slug, loads: page.loader != null, actions: [for (action in page.actions) action.name]}
		], [for (postType in plan.postTypes) postType.name])) {
			final owner = taken.get(method);
			if (owner != null) {
				invalid(owner + " has the name of a generated admin page adapter method");
			}
		}
		for (block in plan.blocks) {
			final render = block.render;
			final owner = render == null ? null : taken.get(PhpTargetRules.adapterMethodKey(PhpTargetRules.renderMethod(block.name)));
			if (owner != null) {
				invalid(owner + " has the name of the render adapter of block " + block.name);
			}
			final loaderOwner = render == null
				|| render.loader == null ? null : taken.get(PhpTargetRules.adapterMethodKey(PhpTargetRules.loadMethod(block.name)));
			if (loaderOwner != null) {
				invalid(loaderOwner + " has the name of the loader method of block " + block.name);
			}
		}
	}

	/**
		A block's stylesheet: a `.css` file in one of the project's asset
		roots, by its path from the project root, that is a regular file and
		not a symbolic link, as are the directories that lead to it, so that
		the published `style.css` is the project's own file. The project
		loader already refuses a symbolic link in an asset root (`WPHX1008`);
		this check repeats it where the file is about to be published, in
		case that changes.
	**/
	static function checkStylesheet(path:String, context:ProjectContext, label:String):Void {
		if (!PluginPlanRules.validAssetPath(path)
			|| !StringTools.endsWith(path, ".css")
			|| !Lambda.exists(context.bootstrap.assetRoots, root -> StringTools.startsWith(path, root + "/"))) {
			invalid(label + " stylesheet is not the path of a .css file in an asset root");
		}
		if (!regularProjectFile(context, path)) {
			throw new CliFailure("WPHX3508", label + " stylesheet " + path + " is not a regular file of the project", 5, "haxe-typing-and-plan", path, [
				"Keep the block's stylesheet as an ordinary file, not a symbolic link, named with its exact letter case, in an asset root of wordpress-hx.json."
			]);
		}
	}

	/**
		Whether `path`, relative to the project root, names a regular file
		through regular directories, none of them a symbolic link, each name
		written with its exact letter case (a file system that ignores case
		would otherwise accept a name that another one refuses), so that wphx
		reads the project's own file.
	**/
	public static function regularProjectFile(context:ProjectContext, path:String):Bool {
		final parts = path.split("/");
		var current = context.bootstrap.root;
		for (index in 0...parts.length) {
			final names = Fs.existsSync(current) && Fs.lstatSync(current).isDirectory() ? Fs.readdirSync(current) : [];
			if (names.indexOf(parts[index]) < 0) {
				return false;
			}
			current = Path.join(current, parts[index]);
			final stats = Fs.lstatSync(current);
			if (stats.isSymbolicLink() || !(index == parts.length - 1 ? stats.isFile() : stats.isDirectory())) {
				return false;
			}
		}
		return true;
	}

	static function sourceRange(range:PluginSourceRange, context:ProjectContext, label:String):Void {
		if (!PluginPlanRules.validSourcePath(range.path) || !PluginPlanRules.inSourceRoot(range.path, context.bootstrap.sourceRoots)) {
			invalid(label + " must belong to a project source root");
		}
		forward(range, label);
	}

	static function forward(range:PluginSourceRange, label:String):Void {
		if (range.endLine < range.startLine || (range.endLine == range.startLine && range.endColumn < range.startColumn)) {
			invalid(label + " source range is reversed");
		}
	}

	/**
		Recheck what `PostTypes.of` derived: one post type per class, outside
		the markup and editor packages, whose simple name gives its URL slug,
		and its post type name unless `name` named one; names that WordPress
		accepts and does not use itself, each once; display text that
		WordPress prints as HTML; each editor feature once, with
		`custom-fields` when the type has meta. For each meta value a
		camelCase field, the key its field gives (or one that `@:key` named)
		that WordPress does not use itself, once per type; a default of its
		type; `(value:T) -> T` sanitize callbacks with T the meta type; and a
		capability that some users have and that needs no object.
	**/
	static function checkPostTypes(plan:PluginPlan, context:ProjectContext, signatures:Map<String, PluginHookCallback>):Void {
		final markup = PluginMarkupCompiler.packageName(context) + ".";
		final entryParts = PluginMacroRuntime.entryPoint(context).split(".");
		entryParts.pop();
		final editor = entryParts.concat(["editor"]).join(".") + ".";
		final classes = new Map<String, Bool>();
		final names = new Map<String, Bool>();
		final slugs = new Map<String, Bool>();
		for (postType in plan.postTypes) {
			final label = "plugin post type " + postType.className;
			if (!PluginPlanRules.haxeTypePath(postType.className) || classes.exists(postType.className)) {
				invalid(label + " is not a unique Haxe type path");
			}
			classes.set(postType.className, true);
			if (StringTools.startsWith(postType.className, markup) || StringTools.startsWith(postType.className, editor)) {
				invalid(label + " is in the markup or editor package");
			}
			if (!PluginPlanRules.validPostTypeClass(postType.className.substr(postType.className.lastIndexOf(".") + 1))) {
				invalid(label + " has a class name that gives no post type name and URL slug");
			}
			if (!PluginPlanRules.validPostType(postType.name)
				|| PluginPlanRules.reservedContentName(postType.name, false) != null
				|| PluginPlanRules.reservedRestSaveHook(postType.name, postType.hiddenFromVisitors) != null
				|| names.exists(postType.name)) {
				invalid(label + " name " + postType.name + " is not a unique post type name that WordPress accepts and does not use itself");
			}
			if (!postType.namedType && postType.name != PluginPlanRules.postTypeName(plan.slug, postType.className)) {
				invalid(label + " name " + postType.name + " is not the one its class gives");
			}
			names.set(postType.name, true);
			checkUrlSlug(label, postType.slug, postType.namedSlug, postType.className, postType.hiddenFromVisitors, slugs);
			if (!PluginPlanRules.validDisplayText(postType.singular) || !PluginPlanRules.validDisplayText(postType.plural)) {
				invalid(label + " singular or plural is outside the plain-text alphabet WordPress prints as HTML");
			}
			final supports = new Map<String, Bool>();
			for (support in postType.supports) {
				if (supports.exists(support)) {
					invalid(label + " supports " + support + " twice");
				}
				supports.set(support, true);
			}
			if (postType.meta.length > 0 && !supports.exists(SupportsCustomFields)) {
				invalid(label + " has post meta but does not support custom-fields, without which WordPress leaves the meta out of its REST API");
			}
			if (postType.hiddenFromVisitors
				&& (postType.hasArchive || supports.exists(SupportsComments) || supports.exists(SupportsTrackbacks))) {
				invalid(label + " is hidden from visitors but has an archive, comments or trackbacks");
			}
			if (postType.menuIcon != "" && !PluginPlanRules.validMenuIcon(postType.menuIcon)) {
				invalid(label + " menu icon is not a Dashicons name");
			}
			sourceRange(postType.location, context, label);
			final fields = new Map<String, Bool>();
			final keys = new Map<String, Bool>();
			for (meta in postType.meta) {
				final metaLabel = label + " meta " + meta.field;
				// Generated PHP method names ignore case.
				if (!PluginPlanRules.validSettingField(meta.field) || fields.exists(meta.field.toLowerCase())) {
					invalid(metaLabel + " is not a camelCase field name of letters that is unique in any letter case");
				}
				fields.set(meta.field.toLowerCase(), true);
				if (!PluginPlanRules.validMetaKey(meta.key) || PluginPlanRules.coreMetaKey(meta.key) || keys.exists(meta.key)) {
					invalid(metaLabel + " key " + meta.key + " is not a unique meta key that WordPress does not use itself");
				}
				if (!meta.namedKey && meta.key != PluginPlanRules.metaKey(plan.slug, meta.field)) {
					invalid(metaLabel + " key " + meta.key + " is not the one its field gives");
				}
				keys.set(meta.key, true);
				if (!PluginPlanRules.validDisplayText(meta.label)) {
					invalid(metaLabel + " label is outside the plain-text alphabet WordPress prints as HTML");
				}
				switch meta.kind {
					case StringMeta(text) if (!PluginPlanRules.printableAscii(text)):
						invalid(metaLabel + " default must use printable ASCII in the current profile");
					case ChoiceMeta(word, words):
						for (index in 0...words.length) {
							if (!PluginPlanRules.printableAscii(words[index]) || words.indexOf(words[index]) != index) {
								invalid(metaLabel + " words must be printable ASCII, each once");
							}
						}
						if (words.indexOf(word) < 0) {
							invalid(metaLabel + " default must be one of its words");
						}
					case _:
				}
				final sanitize = meta.sanitize;
				if (sanitize != null) {
					checkCallback(sanitize, context, signatures);
					final type = PluginPlanRules.metaValue(meta.kind);
					if (sanitize.parameters.length != 1 || sanitize.settings.length != 0 || sanitize.parameters[0].type != type || sanitize.returnType != type) {
						invalid(metaLabel + " sanitize callback " + sanitize.identity() + " must accept and return the meta type");
					}
				}
				final capability = meta.capability;
				if (capability != null && (!RestRules.validCapability(capability) || RestRules.capabilityRefusal(capability) != null)) {
					invalid(metaLabel + " capability " + capability + " is not one that some users have without an object");
				}
				sourceRange(meta.location, context, metaLabel);
			}
		}
	}

	/**
		Recheck the URL slug of a post type or taxonomy: the one its class
		gives, unless `urlSlug` gave one. Only one with pages may have the
		option, and has an address that no other may have; `slugs` collects them.
	**/
	static function checkUrlSlug(label:String, slug:String, named:Bool, className:String, hidden:Bool, slugs:Map<String, Bool>):Void {
		if (!named && slug != PluginPlanRules.postTypeSlug(className)) {
			invalid(label + " URL slug " + slug + " is not the one its class gives");
		}
		if (hidden) {
			if (named) {
				invalid(label + " is hidden from visitors but has a URL slug of its own");
			}
			return;
		}
		if (!PluginPlanRules.validUrlSlug(slug) || PluginPlanRules.reservedContentName(slug, true) != null || slugs.exists(slug)) {
			invalid(label + " URL slug " + slug + " is not a unique one that WordPress accepts and does not use itself");
		}
		slugs.set(slug, true);
	}

	/**
		Recheck what `Taxonomies.of` derived: one taxonomy per class without
		fields, outside the markup and editor packages, whose simple name gives
		its URL slug and its taxonomy name unless an option gave one; names
		that WordPress accepts and does not use itself, each once among the
		taxonomies and post types; URL slugs once among both; display text
		that WordPress prints as HTML; and at least one post type, each once,
		each a post type of the plan, `post` or `page`.
	**/
	static function checkTaxonomies(plan:PluginPlan, context:ProjectContext):Void {
		final markup = PluginMarkupCompiler.packageName(context) + ".";
		final entryParts = PluginMacroRuntime.entryPoint(context).split(".");
		entryParts.pop();
		final editor = entryParts.concat(["editor"]).join(".") + ".";
		final postTypeNames = [for (postType in plan.postTypes) postType.name];
		final classes = new Map<String, Bool>();
		final names = [for (name in postTypeNames) name => true];
		final slugs = [
			for (postType in plan.postTypes)
				if (!postType.hiddenFromVisitors) postType.slug => true
		];
		for (taxonomy in plan.taxonomies) {
			final label = "plugin taxonomy " + taxonomy.className;
			if (!PluginPlanRules.haxeTypePath(taxonomy.className) || classes.exists(taxonomy.className)) {
				invalid(label + " is not a unique Haxe type path");
			}
			classes.set(taxonomy.className, true);
			if (StringTools.startsWith(taxonomy.className, markup) || StringTools.startsWith(taxonomy.className, editor)) {
				invalid(label + " is in the markup or editor package");
			}
			if (!PluginPlanRules.validPostTypeClass(taxonomy.className.substr(taxonomy.className.lastIndexOf(".") + 1))) {
				invalid(label + " has a class name that gives no taxonomy name and URL slug");
			}
			final hidden = PluginPlanRules.hiddenTaxonomy(taxonomy.postTypes, plan.postTypes);
			if (!PluginPlanRules.validTaxonomy(taxonomy.name)
				|| PluginPlanRules.reservedContentName(taxonomy.name, false) != null
				|| PluginPlanRules.reservedRestSaveHook(taxonomy.name, hidden) != null
				|| names.exists(taxonomy.name)) {
				invalid(label + " name " + taxonomy.name + " is not a unique taxonomy name that WordPress accepts and does not use itself");
			}
			if (!taxonomy.namedTaxonomy && taxonomy.name != PluginPlanRules.taxonomyName(plan.slug, taxonomy.className)) {
				invalid(label + " name " + taxonomy.name + " is not the one its class gives");
			}
			names.set(taxonomy.name, true);
			checkUrlSlug(label, taxonomy.slug, taxonomy.namedSlug, taxonomy.className, hidden, slugs);
			if (!PluginPlanRules.validDisplayText(taxonomy.singular) || !PluginPlanRules.validDisplayText(taxonomy.plural)) {
				invalid(label + " singular or plural is outside the plain-text alphabet WordPress prints as HTML");
			}
			if (taxonomy.postTypes.length == 0) {
				invalid(label + " is attached to no post type");
			}
			final attached = new Map<String, Bool>();
			for (postType in taxonomy.postTypes) {
				if (attached.exists(postType)
					|| (postTypeNames.indexOf(postType) < 0 && PluginPlanRules.CORE_POST_TYPE_REFERENCES.indexOf(postType) < 0)) {
					invalid(label + " post type " + postType + " is not a post type of the plugin, post or page, named once");
				}
				attached.set(postType, true);
			}
			sourceRange(taxonomy.location, context, label);
		}
	}

	/** WordPress prints menu titles and field labels as HTML; the macro admits only this plain-text alphabet. */
	static function displayText(value:String, label:String):Void {
		if (!PluginPlanRules.validDisplayText(value)) {
			invalid("plugin settings " + label + " is outside the plain-text alphabet WordPress prints as HTML");
		}
	}

	/**
		Recheck each route against the shared REST rules, the handler naming
		rules, and the reviewed `rest_api_init` contract that registers it.
	**/
	static function checkRoutes(plan:PluginPlan, context:ProjectContext, classes:Map<String, Bool>):Void {
		if (plan.routes.length > 0) {
			// The adapter registers its routes with add_action('rest_api_init', registerRestRoutes, 10, 0):
			// a Void callback that accepts no arguments must fit the reviewed contract.
			checkContract(plan, Action, "rest_api_init", null, {
				className: "wordpresshx.WordPress",
				methodName: "registerRestRoutes",
				parameters: [],
				settings: [],
				returnType: HookVoid,
				location: plan.location
			});
		}
		final adapterMethods = new Map<String, String>();
		for (callback in plan.callbacks()) {
			adapterMethods.set(PhpTargetRules.adapterMethodKey(callback.methodName), callback.identity());
		}
		final handlers = new Map<String, PluginRouteHandler>();
		final registrations = new Map<String, Bool>();
		final abilities = new Map<String, Bool>();
		for (route in plan.routes) {
			if (!RestRules.validNamespace(route.namespace)) {
				invalid("plugin route namespace is not a lowercase plugin/version prefix");
			}
			if (RestRules.coreNamespace(route.namespace)) {
				invalid("plugin route namespace " + route.namespace + " is one in which WordPress 7.0 registers its own routes");
			}
			final groups = switch RestRules.check(route.path) {
				case ValidPath(names): names;
				case InvalidPath(problem): invalid("plugin route path " + RestRules.pathReason(problem));
			};
			switch route.permission {
				case RouteCapability(capability) if (!RestRules.validCapability(capability)):
					invalid("plugin route capability is outside the WordPress capability alphabet");
				case RouteCapability(capability) if (RestRules.refusedCapability(capability) != null):
					invalid("plugin route capability " + capability + " is refused: " + RestRules.refusedCapability(capability));
				case RouteCapability(_) | RoutePublic:
			}
			final handler = route.handler;
			checkHandler(plan, handler, context);
			if (route.method == RouteGet && handler.body != null) {
				invalid("plugin route handler " + handler.identity() + " takes a JSON body, but its route is GET");
			}
			checkSettingsParameters(handler.parameters, handler.settings, classes, "plugin route handler " + handler.identity());
			final pathParameters = handler.parameters;
			for (parameter in pathParameters) {
				if (groups.indexOf(parameter.name) < 0) {
					invalid("plugin route handler " + handler.identity() + " parameter " + parameter.name + " has no named group in " + route.path);
				}
			}
			if (pathParameters.length != groups.length) {
				invalid("plugin route path " + route.path + " has a named group that handler " + handler.identity() + " does not accept");
			}
			checkQuery(handler);
			final previous = handlers.get(handler.identity());
			if (previous == null) {
				final adapterMethod = PhpTargetRules.adapterMethodKey(handler.methodName);
				if (adapterMethods.exists(adapterMethod)) {
					invalid("a plugin route handler shares one PHP adapter method name with another callback");
				}
				adapterMethods.set(adapterMethod, handler.identity());
				handlers.set(handler.identity(), handler);
			} else if (!sameList(previous.parameters, handler.parameters)
				|| !sameQuery(previous.query, handler.query)
				|| !sameBody(previous.body, handler.body)
				|| !sameSettings(previous.settings, handler.settings)
				|| !sameResponse(previous.response, handler.response)
				|| previous.nullable != handler.nullable) {
				invalid("one plugin route handler has two different signatures");
			}
			switch route.permission {
				case RouteCapability(capability):
					final method = PhpTargetRules.permissionMethod(capability);
					final owner = adapterMethods.get(method);
					if (owner != null && owner != method) {
						invalid("a plugin callback shares the PHP adapter method name of a generated permission check");
					}
					adapterMethods.set(method, method);
				case RoutePublic:
			}
			final ability = route.ability;
			if (ability != null) {
				checkAbility(route, ability);
				if (abilities.exists(ability.name)) {
					invalid("plugin route ability name " + ability.name + " is used twice");
				}
				abilities.set(ability.name, true);
			}
			// WordPress calls the first of two routes that match the same requests with the same method.
			final registration = route.method + " " + RestRules.routeKey(route.namespace, route.path);
			if (registrations.exists(registration)) {
				invalid("plugin REST route is duplicated");
			}
			registrations.set(registration, true);
		}
	}

	/** Recheck the rules that `AbilityMacros` checks where an ability is written. */
	static function checkAbility(route:PluginRoute, ability:PluginAbility):Void {
		if (!RestRules.validAbilityName(ability.name)) {
			invalid("plugin route ability name is not lowercase words joined by hyphens");
		}
		for (text in [ability.label, ability.description]) {
			final problem = RestRules.abilityTextProblem(text);
			if (problem != null) {
				invalid("plugin route ability label or description " + problem);
			}
		}
		if (route.permission.match(RoutePublic) && (ability.showInRest || ability.showInMcp)) {
			invalid("plugin route ability " + ability.name + " of a public route is shown in REST or MCP");
		}
		if (route.method == RouteGet && ability.destructive == true) {
			invalid("plugin route ability " + ability.name + " of a GET route is destructive");
		}
	}

	static function checkHandler(plan:PluginPlan, handler:PluginRouteHandler, context:ProjectContext):Void {
		if (!PluginPlanRules.haxeTypePath(handler.className)
			|| !PluginPlanRules.haxeIdentifier(handler.methodName)
			|| PhpTargetRules.reservedAdapterMethod(handler.methodName)) {
			invalid("plugin route handler is not a closed Haxe static method identity");
		}
		uniqueNames(handler.parameters, "plugin route handler parameter");
		for (parameter in handler.parameters) {
			if (PhpTargetRules.isSuperglobal(parameter.name) || PhpTargetRules.REST_ADAPTER_VARIABLES.indexOf(parameter.name) >= 0) {
				invalid("plugin route handler parameter name is reserved in the generated PHP adapter");
			}
			if (parameter.type != HookInt && parameter.type != HookString) {
				invalid("plugin route handler parameter must be Int or String");
			}
		}
		switch handler.response {
			case ResponseRecord(_):
			case ResponseList(_) if (!handler.nullable):
			case ResponseList(_):
				invalid("plugin route handler response may be null only when it is a record");
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseRenderedContent | ResponseUrl:
				invalid("plugin route handler response must be a record or an array");
		}
		for (kind in [ResponseRenderedContent, ResponseUrl]) {
			if (PluginLoaderAdapter.holds(handler.response, kind)
				|| Lambda.exists(handler.body ?? [], field -> PluginLoaderAdapter.holds(field.type, kind))) {
				invalid("only a loader's result holds rendered content or a link");
			}
		}
		checkResponse(handler.response);
		final body = handler.body;
		if (body != null) {
			if (body.length == 0) {
				invalid("plugin route handler body record has no fields");
			}
			final names = new Map<String, Bool>();
			for (field in body) {
				if (!PluginPlanRules.haxeIdentifier(field.name) || names.exists(field.name)) {
					invalid("plugin route handler body field name is not a unique Haxe identifier");
				}
				names.set(field.name, true);
				checkResponse(field.type);
			}
		}
		if (StringTools.startsWith(handler.className, PluginMarkupCompiler.packageName(context) + ".")) {
			invalid("plugin route handler " + handler.identity() + " is in the markup package, which reflaxe.php compiles");
		}
		sourceRange(handler.location, context, "plugin route handler");
	}

	/**
		Every record of a response has fields with unique Haxe identifiers as
		names, and every enum abstract at least one constant, each once; the
		codec admits only String, Int, and Bool values.
	**/
	static function checkResponse(response:PluginResponse):Void {
		switch response {
			case ResponseValue(_) | ResponseRenderedContent | ResponseUrl:
			case ResponseStringEnum(values):
				checkEnumValues(values.length, Lambda.count([for (value in values) value => true]));
			case ResponseIntEnum(values):
				checkEnumValues(values.length, Lambda.count([for (value in values) value => true]));
			case ResponseRecord(fields):
				if (fields.length == 0) {
					invalid("plugin route handler response record has no fields");
				}
				final names = new Map<String, Bool>();
				for (field in fields) {
					if (!PluginPlanRules.haxeIdentifier(field.name) || names.exists(field.name)) {
						invalid("plugin route handler response field name is not a unique Haxe identifier");
					}
					names.set(field.name, true);
					checkResponse(field.type);
				}
			case ResponseList(item):
				checkResponse(item);
		}
	}

	/** An enum abstract's constants: `count` of them, `distinct` of which differ. */
	static function checkEnumValues(count:Int, distinct:Int):Void {
		if (count == 0) {
			invalid("plugin route handler response enum has no values");
		}
		if (distinct != count) {
			invalid("plugin route handler response enum repeats a value");
		}
	}

	static function sameValues<T>(left:Array<T>, right:Array<T>):Bool {
		if (left.length != right.length) {
			return false;
		}
		for (index in 0...left.length) {
			if (left[index] != right[index]) {
				return false;
			}
		}
		return true;
	}

	static function sameResponse(left:PluginResponse, right:PluginResponse):Bool {
		return switch [left, right] {
			case [ResponseValue(a), ResponseValue(b)]: a == b;
			case [ResponseRenderedContent, ResponseRenderedContent] | [ResponseUrl, ResponseUrl]: true;
			case [ResponseStringEnum(a), ResponseStringEnum(b)]: sameValues(a, b);
			case [ResponseIntEnum(a), ResponseIntEnum(b)]: sameValues(a, b);
			case [ResponseList(a), ResponseList(b)]: sameResponse(a, b);
			case [ResponseRecord(a), ResponseRecord(b)]:
				if (a.length != b.length) {
					return false;
				}
				for (index in 0...a.length) {
					if (a[index].name != b[index].name || !sameResponse(a[index].type, b[index].type)) {
						return false;
					}
				}
				true;
			case _: false;
		};
	}

	/**
		A route's query values: fields with unique Haxe identifiers as names
		that WordPress does not read itself, each a `String`, `Int`, `Bool` or
		enum abstract value with a default of its type, and none with the
		name of a path value or a body field, since WordPress keeps one
		`args` schema per name.
	**/
	static function checkQuery(handler:PluginRouteHandler):Void {
		final query = handler.query;
		if (query == null) {
			return;
		}
		if (query.length == 0) {
			invalid("plugin route handler query record has no fields");
		}
		final names = new Map<String, Bool>();
		for (field in query) {
			if (!PluginPlanRules.haxeIdentifier(field.name) || names.exists(field.name)) {
				invalid("plugin route handler query field name is not a unique Haxe identifier");
			}
			names.set(field.name, true);
			if (RestRules.reservedQueryName(field.name)) {
				invalid("plugin route handler query field " + field.name + " has a name that WordPress reads itself");
			}
			if (!RestRules.queryValueType(field.type)) {
				invalid("plugin route handler query field " + field.name + " must hold a String, Int, Bool or enum abstract value");
			}
			checkResponse(field.type);
			switch field.presence {
				case QueryDefault(value) if (!RestRules.queryDefaultFits(field.type, value)):
					invalid("plugin route handler query field " + field.name + " has a default that is not a value of its type");
				case QueryDefault(_) | QueryRequired | QueryOptional:
			}
			final body = handler.body;
			if (Lambda.exists(handler.parameters, parameter -> parameter.name == field.name)
				|| (body != null && Lambda.exists(body, bodyField -> bodyField.name == field.name))) {
				invalid("plugin route handler query field " + field.name + " has the name of a path value or a body field");
			}
		}
	}

	static function sameQuery(left:Null<Array<PluginQueryField>>, right:Null<Array<PluginQueryField>>):Bool {
		if (left == null || right == null) {
			return left == null && right == null;
		}
		if (left.length != right.length) {
			return false;
		}
		for (index in 0...left.length) {
			if (left[index].name != right[index].name
				|| !samePresence(left[index].presence, right[index].presence)
				|| !sameResponse(left[index].type, right[index].type)) {
				return false;
			}
		}
		return true;
	}

	static function samePresence(left:PluginQueryPresence, right:PluginQueryPresence):Bool {
		return switch [left, right] {
			case [QueryRequired, QueryRequired] | [QueryOptional, QueryOptional]: true;
			case [QueryDefault(DefaultString(a)), QueryDefault(DefaultString(b))]: a == b;
			case [QueryDefault(DefaultInt(a)), QueryDefault(DefaultInt(b))]: a == b;
			case [QueryDefault(DefaultBool(a)), QueryDefault(DefaultBool(b))]: a == b;
			case _: false;
		};
	}

	static function sameBody(left:Null<Array<PluginBodyField>>, right:Null<Array<PluginBodyField>>):Bool {
		if (left == null || right == null) {
			return left == null && right == null;
		}
		if (left.length != right.length) {
			return false;
		}
		for (index in 0...left.length) {
			if (left[index].name != right[index].name
				|| left[index].optional != right[index].optional
				|| !sameResponse(left[index].type, right[index].type)) {
				return false;
			}
		}
		return true;
	}

	static function uniqueNames(parameters:Array<PluginHookParameter>, label:String):Void {
		final names = new Map<String, Bool>();
		for (parameter in parameters) {
			if (!PluginPlanRules.haxeIdentifier(parameter.name) || names.exists(parameter.name)) {
				invalid(label + " name is not a unique Haxe identifier");
			}
			names.set(parameter.name, true);
		}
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

	static function sameSettings(left:Array<PluginSettingsParameter>, right:Array<PluginSettingsParameter>):Bool {
		return [for (setting in left) setting.name + ":" + setting.className].join(",") == [
			for (setting in right)
				setting.name + ":" + setting.className
		].join(",");
	}

	/** The contract of a hook as a contract row: the reviewed one, or else the one the plan declares. */
	static function contractRow(plan:PluginPlan, hookName:String):Null<{row:wordpresshx.WordPress.HookContractRow, source:String}> {
		final reviewed = reviewedContract(hookName);
		if (reviewed != null) {
			return {row: reviewed, source: "WordPress"};
		}
		for (declared in plan.hookContracts) {
			if (declared.hookName == hookName) {
				final parameters:Array<String> = [for (parameter in declared.parameters) parameter.type];
				return {
					row: {
						name: declared.hookName,
						kind: declared.kind,
						parameters: parameters,
						result: declared.kind == Filter ? parameters[0] : HookVoid
					},
					source: "declared"
				};
			}
		}
		return null;
	}

	/**
		Recheck a registration against its hook's contract. A registration of
		`PostTypes.afterSave`, which has a `postType`, is an action on
		`wp_after_insert_post` for a post type of the plugin, `post` or
		`page`, whose callback takes `PluginPlanRules.AFTER_SAVE_HOOK_ARGUMENTS`
		as the adapter passes them; only it has a post type.
	**/
	static function checkContract(plan:PluginPlan, kind:PluginHookKind, hookName:String, postType:Null<String>, callback:PluginHookCallback):Void {
		if (postType != null) {
			if (hookName != PluginPlanRules.AFTER_SAVE_HOOK) {
				invalid("plugin hook "
					+ hookName
					+ " names a post type, which only a registration of PostTypes.afterSave on "
					+ PluginPlanRules.AFTER_SAVE_HOOK
					+ " does");
			}
			if (PluginPlanRules.CORE_POST_TYPE_REFERENCES.indexOf(postType) < 0
				&& !Lambda.exists(plan.postTypes, declared -> declared.name == postType)) {
				invalid("plugin hook " + hookName + " runs " + callback.identity() + " for posts of " + postType
					+ ", which is not a post type of the plugin, post or page");
			}
			if (kind != Action) {
				invalid("plugin hook " + hookName + " of a post type is a " + kind + ", not an action");
			}
			checkTakenArguments(callback, hookName, PluginPlanRules.AFTER_SAVE_HOOK_ARGUMENTS);
			return;
		}
		final found = contractRow(plan, hookName);
		if (found == null) {
			invalid("plugin hook " + hookName + " has neither a reviewed WordPress contract nor a declared one");
			return;
		}
		final contract = found.row;
		if (contract.kind != kind) {
			invalid("plugin hook " + hookName + " is a " + found.source + " " + contract.kind + ", not a " + kind);
		}
		final declared = Lambda.find(plan.hookContracts, declared -> declared.hookName == hookName);
		if (declared != null && PluginPlanRules.laidOut(declared.parameters)) {
			checkTakenArguments(callback, hookName, declared.parameters);
			return;
		}
		// Settings objects, after the hook's arguments, come from the options.
		final arguments = callback.parameters;
		if (arguments.length > contract.parameters.length || (kind == Filter && arguments.length == 0)) {
			invalid("plugin hook callback " + callback.identity() + " does not accept a valid argument prefix of " + hookName);
		}
		for (index in 0...arguments.length) {
			if (arguments[index].type != valueType(contract.parameters[index])) {
				invalid("plugin hook callback " + callback.identity() + " parameter " + arguments[index].name + " does not match " + hookName);
			}
		}
		// A markup-package filter returns ServerMarkup where WordPress filters a String.
		final markupForString = callback.returnType == HookMarkup && kind == Filter && contract.result == HookString;
		if (!markupForString && callback.returnType != valueType(contract.result)) {
			invalid("plugin hook callback " + callback.identity() + " return type does not match " + hookName);
		}
	}

	/**
		`PostTypes.saved`, `PostTypes.restSaved` and `PostTypes.afterSave`: the
		callback of an action takes the arguments that are neither skipped nor
		the `WP_Post` whose type the adapter checks, in order.
	**/
	static function checkTakenArguments(callback:PluginHookCallback, hookName:String, arguments:Array<PluginContractParameter>):Void {
		final taken = PluginPlanRules.takenArguments(arguments, callback.parameters.length);
		if (taken.length != callback.parameters.length) {
			invalid("plugin hook callback " + callback.identity() + " takes more arguments than " + hookName + " passes");
		}
		for (index => position in taken) {
			if (callback.parameters[index].type != PluginPlanRules.takenValue(arguments[position].type)) {
				invalid("plugin hook callback "
					+ callback.identity()
					+ " parameter "
					+ callback.parameters[index].name + " does not match " + hookName);
			}
		}
		if (callback.returnType != HookVoid) {
			invalid("plugin hook callback " + callback.identity() + " return type does not match " + hookName);
		}
	}

	/**
		Recheck a hook callback, sanitize callback, or settings page intro: a
		closed Haxe method identity, parameter names PHP accepts, ServerMarkup
		exactly from the markup package, and a range in a project source root.
		One Haxe method has one signature wherever the plan references it.
	**/
	static function checkCallback(callback:PluginHookCallback, context:ProjectContext, signatures:Map<String, PluginHookCallback>):Void {
		if (!PluginPlanRules.haxeTypePath(callback.className)
			|| !PluginPlanRules.haxeIdentifier(callback.methodName)
			|| PhpTargetRules.reservedAdapterMethod(callback.methodName)) {
			invalid("plugin hook callback is not a closed Haxe static method identity");
		}
		for (parameter in callback.parameters) {
			if (!PluginPlanRules.haxeIdentifier(parameter.name) || !PhpTargetRules.acceptsParameter(parameter.name)) {
				invalid("plugin hook callback parameter name is not a Haxe identifier PHP accepts");
			}
			if (parameter.type == HookVoid || parameter.type == HookMarkup) {
				invalid("plugin hook callback parameter cannot be Void or ServerMarkup");
			}
			if (parameter.type == HookWpPost && callback.returnType == HookMarkup) {
				invalid("plugin hook callback " + callback.identity() + " of the markup package cannot take a WP_Post");
			}
		}
		if (callback.returnType == HookWpPost) {
			invalid("plugin hook callback " + callback.identity() + " cannot return a WP_Post");
		}
		// The markup package is the only code reflaxe.php compiles with server HXX,
		// so ServerMarkup comes from there and nothing else does.
		if ((callback.returnType == HookMarkup) != StringTools.startsWith(callback.className, PluginMarkupCompiler.packageName(context) + ".")) {
			invalid("plugin hook callback " + callback.identity() + " must return ServerMarkup exactly when it is in the markup package");
		}
		sourceRange(callback.location, context, "plugin hook callback");
		final previous = signatures.get(callback.identity());
		if (previous == null) {
			signatures.set(callback.identity(), callback);
		} else if (previous.returnType != callback.returnType
			|| !sameList(previous.parameters, callback.parameters)
			|| !sameSettings(previous.settings, callback.settings)) {
			invalid("one plugin callback has two different signatures");
		}
	}

	/** A contract's native type name as an adapter value type. */
	static function valueType(name:String):PluginHookValue {
		for (value in PluginHookValue.ALL) {
			if (value == name) {
				return value;
			}
		}
		return invalid("plugin hook callback type is outside the native adapter types");
	}

	static function header(value:String, label:String):Void {
		if (!PluginPlanRules.safeHeaderValue(value)) {
			invalid("plugin " + label + " is not a safe header value");
		}
		if (!PluginPlanRules.printableAscii(value)) {
			invalid("plugin " + label + " must use printable ASCII in the current profile");
		}
	}

	static function expect(actual:String, expected:String, label:String):Void {
		if (actual != expected) {
			invalid(label + " differs from the authenticated project");
		}
	}

	static function invalid<T>(message:String):T {
		throw new CliFailure("WPHX3301", message, 5, "haxe-typing-and-plan", null, [
			"Keep one WordPress.plugin declaration with literal typed options, then rebuild."
		]);
	}
}
