package negative;

import wordpresshx.CoreHooks;
import wordpresshx.WordPress;
import wordpresshx.api.HookPost;

final class HookPostNullable {
	public static final definition = WordPress.plugin({hooks: [Hook.action(CoreHooks.transitionPostStatus, sent)]});

	public static function sent(newStatus:String, oldStatus:String, post:Null<HookPost>):Void {}
}
