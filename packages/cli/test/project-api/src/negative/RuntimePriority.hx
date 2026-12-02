package negative;

import wordpresshx.WordPress;

final class RuntimePriority {
	static final late = 30;

	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, decorate, late)]});

	public static function decorate(title:String):String {
		return title;
	}
}
