package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A saved action whose callback does not take the post ID. */
final class SavedWrongCallback {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(PostTypes.saved(Post), Tasks.cleanDue)]
	});
}
