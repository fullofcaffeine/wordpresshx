package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class SavedAsFilter {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(PostTypes.saved(Post), Tasks.cleanDue)]
	});
}
