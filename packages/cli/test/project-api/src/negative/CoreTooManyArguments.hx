package negative;

import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

final class CoreTooManyArguments {
	public static final definition = WordPress.plugin({hooks: [Hook.action(CoreHooks.savePost, saved)]});

	public static function saved(postId:Int, update:Bool):Void {}
}
