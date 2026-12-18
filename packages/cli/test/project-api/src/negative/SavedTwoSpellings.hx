package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** One post type's saved action written two ways, which is one hook, and a callback that does not fit it. */
final class SavedTwoSpellings {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [
			Hook.action(PostTypes.saved(Task), Tasks.onSave),
			Hook.action(PostTypes.saved(negative.content.Task), Tasks.onSaveAgain),
			Hook.action(PostTypes.saved(Task), Tasks.cleanDue)
		]
	});
}
