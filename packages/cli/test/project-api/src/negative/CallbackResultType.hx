package negative;

import wordpresshx.CoreHooks;
import wordpresshx.WordPress;
import wordpresshx.api.HookPost;

final class CallbackResultType {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(CoreHooks.getTheExcerpt, longer)]});

	public static function longer(excerpt:String, post:HookPost):Float {
		return 1.5;
	}
}
