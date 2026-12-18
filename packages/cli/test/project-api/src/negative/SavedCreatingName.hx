package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A saved callback that names its flag `creating`, the flag of the REST saved action, which means the opposite. */
final class SavedCreatingName {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [Hook.action(PostTypes.saved(Task), Tasks.onSaveCreating)]
	});
}
