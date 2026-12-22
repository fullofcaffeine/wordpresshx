package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** The action after every save outside a hook. */
final class AfterSaveOutsideHook {
	public static final definition = WordPress.plugin();

	static final saved = PostTypes.afterSave(Post);
}
