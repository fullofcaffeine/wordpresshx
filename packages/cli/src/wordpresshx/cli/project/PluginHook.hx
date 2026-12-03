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

	/** WordPress accepted_args: how many of the hook's arguments the callback takes; its setting parameters come from the options. */
	public function acceptedArgs():Int {
		return [for (parameter in callback.parameters) if (!parameter.setting) parameter].length;
	}
}
