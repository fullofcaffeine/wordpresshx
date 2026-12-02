package negative;

import wordpresshx.WordPress;

final class WrongArgumentType {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, decorate)]});

	public static function decorate(title:String, postId:String):String {
		return title + postId;
	}
}
