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
	public final settingsPages:Array<PluginSettingsPage>;

	public function new(slug:String, profile:String, name:String, description:String, version:String, author:String, license:String, namespace:String,
			sourcePath:String, startLine:Int, startColumn:Int, endLine:Int, endColumn:Int, hooks:Array<PluginHook>, ?settingsPages:Array<PluginSettingsPage>) {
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
		this.settingsPages = settingsPages == null ? [] : settingsPages.copy();
	}

	/** Hook callbacks and setting sanitize callbacks are Haxe code, so they are what require the private runtime. */
	public function hasPrivateRuntime():Bool {
		return hooks.length > 0 || settingsPages.length > 0;
	}

	/** Every distinct Haxe method a generated adapter calls: hook callbacks, then sanitize callbacks. */
	public function runtimeCallbacks():Array<PluginHookCallback> {
		final result = callbacks();
		final seen = [for (callback in result) callback.identity() => true];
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
}
