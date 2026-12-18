package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** The REST saved action outside a hook. */
final class RestSavedOutsideHook {
	public static final definition = WordPress.plugin();

	static final saved = PostTypes.restSaved(Post);
}
