package negative;

import wordpresshx.WordPress;

final class DeclaredWordPressName {
	public static final fired:ActionHook<(postId:Int) -> Void> = Hook.declareAction("pre-upload-ui");

	public static final definition = WordPress.plugin({hooks: [Hook.action(fired, count)]});

	public static function count(postId:Int):Void {}
}
