package negative;

import wordpresshx.WordPress;

final class ActionWithArguments {
	public static final definition = WordPress.plugin({hooks: [Hook.action(Hooks.init, boot)]});

	public static function boot(stage:String):Void {}
}
