package wordpresshx.cli.project;

/** Closed compiler-collected definition for one native plugin artifact. */
class PluginPlan {
	public final slug:String;
	public final profile:String;
	public final name:String;
	public final description:String;
	public final version:String;
	public final author:String;
	public final license:String;
	public final namespace:String;
	public final sourcePath:String;
	public final startLine:Int;
	public final startColumn:Int;
	public final endLine:Int;
	public final endColumn:Int;
	public final hooks:Array<PluginHook>;
	public final routes:Array<PluginRoute>;

	public function new(slug:String, profile:String, name:String, description:String, version:String, author:String, license:String, namespace:String,
			sourcePath:String, startLine:Int, startColumn:Int, endLine:Int, endColumn:Int, hooks:Array<PluginHook>, ?routes:Array<PluginRoute>) {
		this.slug = slug;
		this.profile = profile;
		this.name = name;
		this.description = description;
		this.version = version;
		this.author = author;
		this.license = license;
		this.namespace = namespace;
		this.sourcePath = sourcePath;
		this.startLine = startLine;
		this.startColumn = startColumn;
		this.endLine = endLine;
		this.endColumn = endColumn;
		this.hooks = hooks.copy();
		this.routes = routes == null ? [] : routes.copy();
	}

	/**
		Hook callbacks and route handlers outside the markup package are
		compiled by stock Haxe, so they are what require the private runtime.
	**/
	public function hasPrivateRuntime():Bool {
		return privateCallbacks().length > 0 || routes.length > 0;
	}

	/** Distinct callbacks that the private stock-Haxe runtime compiles, in first-registration order. */
	public function privateCallbacks():Array<PluginHookCallback> {
		return [for (callback in callbacks()) if (callback.returnType != HookMarkup) callback];
	}

	/** Distinct callbacks of the markup package, which reflaxe.php compiles, in first-registration order. */
	public function markupCallbacks():Array<PluginHookCallback> {
		return [for (callback in callbacks()) if (callback.returnType == HookMarkup) callback];
	}

	/** Distinct callbacks in first-registration order; one native adapter method each. */
	public function callbacks():Array<PluginHookCallback> {
		final seen = new Map<String, Bool>();
		final result:Array<PluginHookCallback> = [];
		for (hook in hooks) {
			if (!seen.exists(hook.callback.identity())) {
				seen.set(hook.callback.identity(), true);
				result.push(hook.callback);
			}
		}
		return result;
	}

	/** Distinct route handlers in first-registration order; one native adapter method each. */
	public function routeHandlers():Array<PluginRouteHandler> {
		final seen = new Map<String, Bool>();
		final result:Array<PluginRouteHandler> = [];
		for (route in routes) {
			if (!seen.exists(route.handler.identity())) {
				seen.set(route.handler.identity(), true);
				result.push(route.handler);
			}
		}
		return result;
	}

	/** Distinct route capabilities in first-registration order; one native permission method each. */
	public function capabilities():Array<String> {
		final result:Array<String> = [];
		for (route in routes) {
			switch route.permission {
				case RouteCapability(name) if (result.indexOf(name) < 0):
					result.push(name);
				case RouteCapability(_) | RoutePublic:
			}
		}
		return result;
	}
}
