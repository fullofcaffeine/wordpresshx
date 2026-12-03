package wordpresshx.cli.project;

import wordpress.hx.compiler.php.profile.PluginHeader;
import wordpresshx.cli.project.PluginBlockRender.PluginRenderSettings;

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
	public final settingsPages:Array<PluginSettingsPage>;

	/** `false` unless the declaration names the plugin's own update server. */
	public final updateUri:String;

	/** The settings each dynamic block's render function takes after its attributes, one entry per dynamic block of the editor entry. */
	public final blockRenders:Array<PluginRenderSettings>;

	public function new(slug:String, profile:String, name:String, description:String, version:String, author:String, license:String, namespace:String,
			sourcePath:String, startLine:Int, startColumn:Int, endLine:Int, endColumn:Int, hooks:Array<PluginHook>, ?routes:Array<PluginRoute>,
			?settingsPages:Array<PluginSettingsPage>, ?updateUri:String, ?blockRenders:Array<PluginRenderSettings>) {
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
		this.settingsPages = settingsPages == null ? [] : settingsPages.copy();
		this.updateUri = updateUri == null ? PluginHeader.NO_UPDATE_URI : updateUri;
		this.blockRenders = blockRenders == null ? [] : blockRenders.copy();
	}

	/** Every setting of every settings page, in declaration order. */
	public function settings():Array<PluginSetting> {
		return [for (page in settingsPages) for (setting in page.settings) setting];
	}

	/** The settings the render function of this dynamic block takes after its attributes, as the plan records them. */
	public function renderSettings(block:String, className:String, methodName:String):Array<PluginSetting> {
		for (render in blockRenders) {
			if (render.block == block) {
				if (render.className != className || render.methodName != methodName) {
					throw new wordpresshx.cli.CliFailure("WPHX3301", "the plugin plan records another render function for block " + block, 6,
						"haxe-typing-and-plan", null, ["Rebuild; the plugin plan and the editor entry must come from the same build."]);
				}
				return render.settings.copy();
			}
		}
		throw new wordpresshx.cli.CliFailure("WPHX3301", "the plugin plan does not record the render function of block " + block, 6, "haxe-typing-and-plan",
			null, ["Rebuild; the plugin plan and the editor entry must come from the same build."]);
	}

	/** The main plugin file's header, at the WordPress 7.0 and PHP 7.4 floor of the wp70-release profile. */
	public function header():PluginHeader {
		return new PluginHeader(name, description, version, "7.0", "7.4", author, license, slug, "/languages", false, null, null, null, updateUri);
	}

	/**
		Hook callbacks outside the markup package, route handlers, and setting
		sanitize callbacks are compiled by stock Haxe, so they are what require
		the private runtime.
	**/
	public function hasPrivateRuntime():Bool {
		return privateCallbacks().length > 0 || routes.length > 0 || settingsPages.length > 0;
	}

	/**
		Every distinct hook callback outside the markup package and every
		sanitize callback, in that order: what the private stock-Haxe runtime
		compiles. Route handlers are listed by `routeHandlers`, markup callbacks
		by `markupCallbacks`.
	**/
	public function privateCallbacks():Array<PluginHookCallback> {
		final result = [for (callback in callbacks()) if (callback.returnType != HookMarkup) callback];
		final seen = [for (callback in callbacks()) callback.identity() => true];
		for (page in settingsPages) {
			for (setting in page.settings) {
				if (!seen.exists(setting.sanitize.identity())) {
					seen.set(setting.sanitize.identity(), true);
					result.push(setting.sanitize);
				}
			}
		}
		return result;
	}

	/** Distinct callbacks of the markup package, which reflaxe.php compiles, in first-registration order. */
	public function markupCallbacks():Array<PluginHookCallback> {
		return [for (callback in callbacks()) if (callback.returnType == HookMarkup) callback];
	}

	/** The settings pages that print a markup-package intro above their form. */
	public function introPages():Array<PluginSettingsPage> {
		return [for (page in settingsPages) if (page.intro != null) page];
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
