package negative;

import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

final class CoreKindMismatch {
	public static final definition = WordPress.plugin({hooks: [Hook.action(CoreHooks.theContent, show)]});

	public static function show(content:String):Void {}
}
