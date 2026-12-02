package negative;

import wordpresshx.WordPress;

final class OutsidePlugin {
	public static final definition = WordPress.plugin();
	public static final stray = Hook.action(Hooks.init, boot);

	public static function boot():Void {}
}
