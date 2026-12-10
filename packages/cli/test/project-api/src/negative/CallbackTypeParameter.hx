package negative;

import wordpresshx.WordPress;

final class CallbackTypeParameter {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, decorate)]});

	public static function decorate<T>(title:String):String {
		return title;
	}
}
