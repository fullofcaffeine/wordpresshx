package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class SavedOutsideHook {
	public static final definition = WordPress.plugin();

	static final saved = PostTypes.saved(Post);
}
