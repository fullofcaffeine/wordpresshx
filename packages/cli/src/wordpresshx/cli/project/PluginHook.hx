package wordpresshx.cli.project;

import wordpress.hx.compiler.php.profile.WordPressHookKind;

/** One native add_action/add_filter registration, in declared order. */
class PluginHook {
	public final kind:WordPressHookKind;
	public final hookName:String;
	public final priority:Int;
	public final callback:PluginHookCallback;

	public function new(kind:WordPressHookKind, hookName:String, priority:Int, callback:PluginHookCallback) {
		this.kind = kind;
		this.hookName = hookName;
		this.priority = priority;
		this.callback = callback;
	}

	/** WordPress accepted_args: the callback's own parameter count (prefix-safe). */
	public function acceptedArgs():Int {
		return callback.parameters.length;
	}
}
