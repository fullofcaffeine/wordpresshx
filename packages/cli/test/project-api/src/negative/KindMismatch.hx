package negative;

import wordpresshx.WordPress;

final class KindMismatch {
	public static final definition = WordPress.plugin({hooks: [Hook.action(Hooks.theTitle, decorate)]});

	public static function decorate(title:String):Void {}
}
