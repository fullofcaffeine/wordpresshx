package negative;

import wordpresshx.WordPress;

final class CoreDeclaredOtherKind {
	public static final saved:FilterHook<(postId:Int) -> Int> = Hook.declareFilter("save_post");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(saved, savedId)]});

	public static function savedId(postId:Int):Int {
		return postId;
	}
}
