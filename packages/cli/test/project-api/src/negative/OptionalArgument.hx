package negative;

import wordpresshx.WordPress;

final class OptionalArgument {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, decorate)]});

	public static function decorate(title:String, ?postId:Int):String {
		return title;
	}
}
