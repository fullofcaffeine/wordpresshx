package negative;

import wordpresshx.WordPress;
import wordpresshx.CoreHooks;

/** Compiled as the plugin save (PROJECT_IDS), whose hooks start with `save_`. */
final class FireCoreHookOwnPrefix {
	public static function save():Void {
		CoreHooks.savePost.fire(7);
	}
}
