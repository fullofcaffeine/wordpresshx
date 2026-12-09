package negative;

import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

final class CoreWrongArgumentType {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(CoreHooks.commentsOpen, closed)]});

	public static function closed(open:Bool, postId:String):Bool {
		return false;
	}
}
