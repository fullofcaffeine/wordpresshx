package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** The saved action outside a hook. */
final class SavedOutsideHook {
	public static final definition = WordPress.plugin();

	static final saved = PostTypes.saved(Post);
}
