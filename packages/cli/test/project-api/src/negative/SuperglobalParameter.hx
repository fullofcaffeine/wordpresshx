package negative;

import wordpresshx.WordPress;

final class SuperglobalParameter {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, decorate)]});

	public static function decorate(_GET:String):String {
		return _GET;
	}
}
