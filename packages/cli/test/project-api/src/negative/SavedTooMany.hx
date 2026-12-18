package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A saved callback with a parameter after the update flag. */
final class SavedTooMany {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [Hook.action(PostTypes.saved(Task), Tasks.onSaveMore)]
	});
}
