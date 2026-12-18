package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class SavedWrongCallback {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(PostTypes.saved(Post), Tasks.cleanDue)]
	});
}
