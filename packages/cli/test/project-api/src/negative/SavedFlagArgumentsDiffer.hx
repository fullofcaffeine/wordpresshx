package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** One callback with a flag on the saved action and on the REST saved action, whose flags mean the opposite. */
final class SavedFlagArgumentsDiffer {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [
			Hook.action(PostTypes.saved(Task), Tasks.onSaveFlag),
			Hook.action(PostTypes.restSaved(Task), Tasks.onSaveFlag)
		]
	});
}
