package negative;

import wordpresshx.WordPress;

final class DeclaredOpenName {
	public static final fired:ActionHook<(postId:Int) -> Void> = Hook.declareAction("acf/");

	public static final definition = WordPress.plugin({hooks: [Hook.action(fired, count)]});

	public static function count(postId:Int):Void {}
}
