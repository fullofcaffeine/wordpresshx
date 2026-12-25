package negative;

import wordpresshx.CoreHooks;
import wordpresshx.WordPress;
import wordpresshx.api.HookPost;

final class CoreTooManyArguments {
	public static final definition = WordPress.plugin({hooks: [Hook.action(CoreHooks.savePost, saved)]});

	public static function saved(postId:Int, post:HookPost, update:Bool, before:HookPost):Void {}
}
