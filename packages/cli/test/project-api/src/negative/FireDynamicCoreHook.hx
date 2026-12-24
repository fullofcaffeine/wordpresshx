package negative;

import wordpresshx.WordPress;

/** Compiled as the plugin save-post (PROJECT_IDS): WordPress fires `save_post_<post type>` itself. */
final class FireDynamicCoreHook {
	static final product:ActionHook<(postId:Int) -> Void> = Hook.declareAction("save_post_product");

	public static function save():Void {
		product.fire(7);
	}
}
