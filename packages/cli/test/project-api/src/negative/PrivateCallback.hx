package negative;

import wordpresshx.WordPress;

final class PrivateCallback {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, decorate)]});

	static function decorate(title:String):String {
		return title;
	}
}
