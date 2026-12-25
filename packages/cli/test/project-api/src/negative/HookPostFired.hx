package negative;

import wordpresshx.WordPress;
import wordpresshx.api.HookPost;

final class HookPostFired {
	public static final shown:ActionHook<(post:HookPost) -> Void> = Hook.declareAction("hook_tracer_shown");

	public static function show(post:HookPost):Void {
		shown.fire(post);
	}
}
