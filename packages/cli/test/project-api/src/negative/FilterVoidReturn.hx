package negative;

import wordpresshx.WordPress;

final class FilterVoidReturn {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, logTitle)]});

	public static function logTitle(title:String):Void {}
}
