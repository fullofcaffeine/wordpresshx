package wordpresshx.cli.project;

import wordpresshx.cli.CliFailure;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules;

/**
	One argument that WordPress passes a hook adapter: its PHP parameter's
	name, what WordPress passes there (`ContractSkipped` for one that no
	callback takes, `ContractPostOfType` for the `WP_Post` whose type the
	adapter of `PostTypes.afterSave` checks), and the index of the callback
	parameter that takes it, or null.
**/
typedef HookArgument = {
	final name:String;
	final type:PluginContractValue;
	final parameter:Null<Int>;
}

/**
	Queries on a plugin plan that the emitters share. With
	`using wordpresshx.cli.project.PluginPlanTools`, they read as methods of
	the plan types, such as `plan.callbacks()`.
**/
class PluginPlanTools {
	/** A Haxe method as `<class>.<method>`: the identity of a hook callback, route handler, or render function. */
	public static function identity(method:{final className:String; final methodName:String;}):String {
		return method.className + "." + method.methodName;
	}

	/**
		WordPress accepted_args: how many of the hook's arguments the
		callback's adapter takes, up to the last one the callback takes
		(`hookArguments`); its settings objects come from the options.
	**/
	public static function acceptedArgs(plan:PluginPlan, hook:PluginHook):Int {
		return hookArguments(plan, hook.hookName, hook.postType, hook.callback).length;
	}

	/**
		The arguments that WordPress passes a callback's adapter on `hookName`,
		in order, up to the last one the callback takes: each with the index
		of the callback parameter that takes it, or null for one that the
		adapter receives and passes to no callback. Most hooks pass a
		callback its parameters as their leading arguments. The contracts of
		`PostTypes.saved` and `PostTypes.restSaved` hold arguments that no
		callback takes (`ContractSkipped`) and a `WP_Post` that a callback takes
		as its ID (`ContractPostId`). A registration of `PostTypes.afterSave`,
		which has a `postType`, takes `PluginPlanRules.AFTER_SAVE_HOOK_ARGUMENTS`,
		whose `WP_Post` the adapter receives also when the callback takes no
		argument after it (`ContractPostOfType`).
	**/
	public static function hookArguments(plan:PluginPlan, hookName:String, postType:Null<String>, callback:PluginHookCallback):Array<HookArgument> {
		final contract = Lambda.find(plan.hookContracts, contract -> contract.hookName == hookName);
		final arguments = postType != null ? PluginPlanRules.AFTER_SAVE_HOOK_ARGUMENTS : contract == null ? null : contract.parameters;
		if (arguments == null || !PluginPlanRules.laidOut(arguments)) {
			return [
				for (index => parameter in callback.parameters)
					{name: parameter.name, type: contractValue(parameter.type, callback), parameter: index}
			];
		}
		final taken = PluginPlanRules.takenArguments(arguments, callback.parameters.length);
		if (taken.length != callback.parameters.length) {
			throw new CliFailure("WPHX5200", "hook callback " + identity(callback) + " takes more arguments than " + hookName + " passes", 6,
				"private-php-emission");
		}
		var last = taken.length == 0 ? -1 : taken[taken.length - 1];
		for (index => argument in arguments) {
			if (argument.type == ContractPostOfType && index > last) {
				last = index;
			}
		}
		return [
			for (index in 0...last + 1) {
				final position = taken.indexOf(index);
				final checked = arguments[index].type == ContractPostOfType;
				position < 0 ? {
					name: freeName(callback, checked ? arguments[index].name : "unused" + (index + 1)),
					type: checked ? ContractPostOfType : ContractSkipped,
					parameter: null
				} : {
					name: callback.parameters[position].name,
					type: arguments[index].type,
					parameter: position
				};
			}
		];
	}

	/**
		The adapter's name for an argument that it passes to no callback: `name`
		(`unused<place>`, or `post` for the `WP_Post` whose type it checks),
		with `_` added while a parameter of the callback has it.
	**/
	static function freeName(callback:PluginHookCallback, name:String):String {
		var free = name;
		while (Lambda.exists(callback.parameters, parameter -> parameter.name == free)) {
			free += "_";
		}
		return free;
	}

	static function contractValue(type:PluginHookValue, callback:PluginHookCallback):PluginContractValue {
		final value = PluginPlanRules.contractValue(type);
		if (value == null) {
			throw new CliFailure("WPHX5200", "hook callback " + identity(callback) + " takes a parameter of type " + type, 6, "private-php-emission");
		}
		return value;
	}

	/**
		The arguments of a callback's adapter (`hookArguments`), which are the
		same on every hook it is registered on: the macro and the plan reader
		refuse a callback whose hooks pass its parameters differently.
	**/
	public static function adapterArguments(plan:PluginPlan, callback:PluginHookCallback):Array<HookArgument> {
		final hook = Lambda.find(plan.hooks, hook -> identity(hook.callback) == identity(callback));
		return hook == null ? hookArguments(plan, "", null, callback) : hookArguments(plan, hook.hookName, hook.postType, callback);
	}

	/**
		The post type of a callback of `PostTypes.afterSave`, whose adapter
		skips a post of another type; null for every other callback. It is
		the same on every registration of the callback: the macro and the
		plan reader refuse a callback whose registrations differ in it.
	**/
	public static function afterSavePostType(plan:PluginPlan, callback:PluginHookCallback):Null<String> {
		final hook = Lambda.find(plan.hooks, hook -> identity(hook.callback) == identity(callback));
		return hook == null ? null : hook.postType;
	}

	/** Whether a hook callback takes a post, so that its adapter needs `PhpTargetRules.HOOK_POSTS_CLASS`. */
	public static function takesPosts(plan:PluginPlan):Bool {
		return Lambda.exists(plan.hooks, hook -> Lambda.exists(hook.callback.parameters, parameter -> parameter.type == HookWpPost));
	}

	/** Every setting of every settings page, in declaration order. */
	public static function settings(plan:PluginPlan):Array<PluginSetting> {
		return [for (page in plan.settingsPages) for (setting in page.settings) setting];
	}

	/** The dynamic blocks, in declared order, each with its render function. */
	public static function dynamicBlocks(plan:PluginPlan):Array<{block:PluginBlock, render:PluginRenderCall}> {
		return [
			for (block in plan.blocks) {
				final render = block.render;
				if (render != null) {block: block, render: render};
			}
		];
	}

	/** Whether the plugin has an editor script: it declares blocks or `editor` entries. */
	public static function hasEditorScript(plan:PluginPlan):Bool {
		return plan.blocks.length > 0 || plan.editor.length > 0;
	}

	/**
		Hook callbacks outside the markup package, route handlers, setting
		and post meta sanitize callbacks, and loaders are compiled by stock
		Haxe, so they are what require the private runtime. Settings pages, admin pages and
		post types require it too: their generated methods ship with it.
	**/
	public static function hasPrivateRuntime(plan:PluginPlan):Bool {
		return privateCallbacks(plan).length > 0 || plan.routes.length > 0 || plan.settingsPages.length > 0 || plan.postTypes.length > 0
			|| plan.taxonomies.length > 0 || plan.adminPages.length > 0 || loaders(plan).length > 0;
	}

	/**
		The loaders of the dynamic blocks, in block order, then of the
		settings page intros, in page order, then of the admin pages, each
		followed by its actions' functions; one adapter method each.
	**/
	public static function loaders(plan:PluginPlan):Array<PluginLoader> {
		final result:Array<PluginLoader> = [];
		for (block in plan.blocks) {
			final render = block.render;
			final loader = render == null ? null : render.loader;
			if (loader != null) {
				result.push(loader);
			}
		}
		for (page in plan.settingsPages) {
			final loader = page.introLoader;
			if (loader != null) {
				result.push(loader);
			}
		}
		for (page in plan.adminPages) {
			final loader = page.loader;
			if (loader != null) {
				result.push(loader);
			}
			for (action in page.actions) {
				result.push(action.handler);
			}
		}
		return result;
	}

	/** Every action of every admin page, in declared order. */
	public static function adminActions(plan:PluginPlan):Array<PluginAdminAction> {
		return [for (page in plan.adminPages) for (action in page.actions) action];
	}

	/** The capabilities that a user needs to run an action of `page`: the page's, and the action's own when it differs. */
	public static function requiredCapabilities(action:PluginAdminAction, page:PluginAdminPage):Array<String> {
		return action.capability == null
			|| action.capability == page.capability ? [page.capability] : [page.capability, action.capability];
	}

	/** The post type of the class `className`, which the plan reader checked. */
	public static function postTypeOf(plan:PluginPlan, className:String):PluginPostType {
		final found = Lambda.find(plan.postTypes, postType -> postType.className == className);
		if (found == null) {
			throw new wordpresshx.cli.CliFailure("WPHX5200", "the plugin plan has no post type of the class " + className, 6, "private-php-emission");
		}
		return found;
	}

	/** The post types that the forms of admin pages name, each once, in the plan's order. */
	public static function formPostTypes(plan:PluginPlan):Array<PluginPostType> {
		final named = [
			for (action in adminActions(plan))
				for (field in action.fields)
					switch field.type {
						case FormPost(className):
							className;
						case FormValue(_):
							continue;
					}
		];
		return [
			for (postType in plan.postTypes)
				if (named.indexOf(postType.className) >= 0) postType
		];
	}

	/**
		Every distinct hook callback outside the markup package and every
		sanitize callback of a setting, then of a post meta value, then the
		message function of every admin notice outside the markup package, in
		that order: what the private stock-Haxe runtime
		compiles. Route handlers are listed by `routeHandlers`, markup callbacks
		by `markupCallbacks`, and markup notices by `markupNotices`.
	**/
	public static function privateCallbacks(plan:PluginPlan):Array<PluginHookCallback> {
		final distinct = callbacks(plan);
		final result = [for (callback in distinct) if (callback.returnType != HookMarkup) callback];
		final seen = [for (callback in distinct) identity(callback) => true];
		for (page in plan.settingsPages) {
			for (setting in page.settings) {
				final sanitize = setting.sanitize;
				if (sanitize != null && !seen.exists(identity(sanitize))) {
					seen.set(identity(sanitize), true);
					result.push(sanitize);
				}
			}
		}
		for (postType in plan.postTypes) {
			for (meta in postType.meta) {
				final sanitize = meta.sanitize;
				if (sanitize != null && !seen.exists(identity(sanitize))) {
					seen.set(identity(sanitize), true);
					result.push(sanitize);
				}
			}
		}
		for (notice in plan.notices) {
			final message = notice.message;
			if (message.returnType != HookMarkup && !seen.exists(identity(message))) {
				seen.set(identity(message), true);
				result.push(message);
			}
		}
		return result;
	}

	/** The admin notices whose message function is in the markup package, which reflaxe.php compiles, in declared order. */
	public static function markupNotices(plan:PluginPlan):Array<PluginAdminNotice> {
		return [for (notice in plan.notices) if (notice.message.returnType == HookMarkup) notice];
	}

	/** Distinct callbacks of the markup package, which reflaxe.php compiles, in first-registration order. */
	public static function markupCallbacks(plan:PluginPlan):Array<PluginHookCallback> {
		return [
			for (callback in callbacks(plan))
				if (callback.returnType == HookMarkup) callback
		];
	}

	/** The settings pages that print a markup-package intro above their form. */
	public static function introPages(plan:PluginPlan):Array<PluginSettingsPage> {
		return [for (page in plan.settingsPages) if (page.intro != null) page];
	}

	/**
		Distinct hook callbacks in first-registration order, then the
		lifecycle callbacks (activation, deactivation, uninstall) that are not
		hook callbacks too; one native adapter method each.
	**/
	public static function callbacks(plan:PluginPlan):Array<PluginHookCallback> {
		final seen = new Map<String, Bool>();
		final result:Array<PluginHookCallback> = [];
		for (callback in [for (hook in plan.hooks) hook.callback].concat(lifecycleCallbacks(plan))) {
			if (!seen.exists(identity(callback))) {
				seen.set(identity(callback), true);
				result.push(callback);
			}
		}
		return result;
	}

	/** The plugin's activation, deactivation, and uninstall callbacks that it declares, in that order. */
	public static function lifecycleCallbacks(plan:PluginPlan):Array<PluginHookCallback> {
		final lifecycle = plan.lifecycle;
		return [
			for (callback in [lifecycle.activate, lifecycle.deactivate, lifecycle.uninstall])
				if (callback != null) callback
		];
	}

	/**
		The options that uninstalling the plugin deletes on each site: every
		option of its settings, in declaration order, unless the plugin keeps
		its data. The plan reader checked that each one starts with the
		plugin's option prefix and is not an option that
		`PluginPlanRules.coreOption` knows WordPress to use.
	**/
	public static function uninstallOptions(plan:PluginPlan):Array<String> {
		return plan.lifecycle.keepDataOnUninstall ? [] : [for (setting in settings(plan)) setting.name];
	}

	/** Distinct route handlers in first-registration order; one native adapter method each. */
	public static function routeHandlers(plan:PluginPlan):Array<PluginRouteHandler> {
		final seen = new Map<String, Bool>();
		final result:Array<PluginRouteHandler> = [];
		for (route in plan.routes) {
			if (!seen.exists(identity(route.handler))) {
				seen.set(identity(route.handler), true);
				result.push(route.handler);
			}
		}
		return result;
	}

	/** Distinct route capabilities in first-registration order; one native permission method each. */
	public static function capabilities(plan:PluginPlan):Array<String> {
		final result:Array<String> = [];
		for (route in plan.routes) {
			switch route.permission {
				case RouteCapability(name) if (result.indexOf(name) < 0):
					result.push(name);
				case RouteCapability(_) | RoutePublic:
			}
		}
		return result;
	}

	/**
		The names besides WordPress's own that the plugin's generated PHP
		checks as capabilities, sorted: of routes, settings pages, notices,
		admin pages, their actions and post meta. The coding standards are
		told to know them. A name that `Capability.custom` refuses
		(`RestRules.customCapabilityRefusal`) stays out, so they report it.
	**/
	public static function customCapabilities(plan:PluginPlan):Array<String> {
		final named:Array<Null<String>> = [for (name in capabilities(plan)) name];
		for (page in plan.settingsPages) {
			named.push(page.capability);
		}
		for (notice in plan.notices) {
			named.push(notice.capability);
		}
		for (page in plan.adminPages) {
			named.push(page.capability);
			for (action in page.actions) {
				named.push(action.capability);
			}
		}
		for (postType in plan.postTypes) {
			for (meta in postType.meta) {
				named.push(meta.capability);
			}
		}
		final result:Array<String> = [];
		for (name in named) {
			if (name != null
				&& result.indexOf(name) < 0
				&& !RestRules.coreCapability(name)
				&& RestRules.customCapabilityRefusal(name) == null) {
				result.push(name);
			}
		}
		result.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		return result;
	}

	/** The named groups of a route's path, in pattern order; each is one handler parameter. */
	public static function groups(route:PluginRoute):Array<String> {
		return switch RestRules.check(route.path) {
			case ValidPath(names): names;
			case InvalidPath(problem): throw new CliFailure("WPHX5200", "REST route path " + RestRules.pathReason(problem), 6, "private-php-emission");
		};
	}

	/** The handler parameter for one named group. */
	public static function parameter(route:PluginRoute, group:String):PluginHookParameter {
		for (parameter in route.handler.parameters) {
			if (parameter.name == group) {
				return parameter;
			}
		}
		throw new CliFailure("WPHX5200", "REST route group " + group + " has no handler parameter", 6, "private-php-emission");
	}
}
