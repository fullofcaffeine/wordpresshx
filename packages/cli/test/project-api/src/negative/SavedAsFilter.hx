package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** The saved action registered as a filter. */
final class SavedAsFilter {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(PostTypes.saved(Post), Tasks.cleanDue)]
	});
}
