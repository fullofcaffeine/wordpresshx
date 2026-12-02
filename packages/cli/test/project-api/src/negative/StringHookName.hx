package negative;

import wordpresshx.WordPress;

final class StringHookName {
	public static final definition = WordPress.plugin({hooks: [Hook.filter("the_title", decorate)]});

	public static function decorate(title:String):String {
		return title;
	}
}
