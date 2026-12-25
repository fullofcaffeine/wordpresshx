package negative;

import wordpresshx.CoreHooks;
import wordpresshx.WordPress;
import wordpresshx.api.HookPost;

final class HookPostForInt {
	public static final definition = WordPress.plugin({hooks: [Hook.action(CoreHooks.savePost, saved)]});

	public static function saved(post:HookPost):Void {}
}
