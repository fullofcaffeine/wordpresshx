package negative;

import wordpresshx.WordPress;

final class TooManyArguments {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, decorate)]});

	public static function decorate(title:String, postId:Int, suffix:String):String {
		return title + suffix;
	}
}
