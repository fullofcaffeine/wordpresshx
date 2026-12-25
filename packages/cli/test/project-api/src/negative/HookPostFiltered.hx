package negative;

import wordpresshx.WordPress;
import wordpresshx.api.HookPost;

final class HookPostFiltered {
	public static final post:FilterHook<(post:HookPost) -> HookPost> = Hook.declareFilter("hook_tracer_post");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(post, keep)]});

	public static function keep(post:HookPost):HookPost {
		return post;
	}
}
