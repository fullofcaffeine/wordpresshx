package negative;

import wordpresshx.CoreHooks;
import wordpresshx.WordPress;
import wordpresshx.api.Post;

final class HookPostAsRecord {
	public static final definition = WordPress.plugin({hooks: [Hook.action(CoreHooks.transitionPostStatus, sent)]});

	public static function sent(newStatus:String, oldStatus:String, post:Post):Void {}
}
