package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A saved callback whose update flag is not a Bool. */
final class SavedUpdateType {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [Hook.action(PostTypes.saved(Task), Tasks.onSaveText)]
	});
}
