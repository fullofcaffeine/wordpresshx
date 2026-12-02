package negative;

import wordpresshx.WordPress;

final class ActionReturnsValue {
	public static final definition = WordPress.plugin({hooks: [Hook.action(Hooks.init, boot)]});

	public static function boot():String {
		return "booted";
	}
}
