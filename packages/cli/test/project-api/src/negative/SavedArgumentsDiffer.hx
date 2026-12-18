package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** One callback on the saved action and on the REST saved action, which pass its post ID from different places. */
final class SavedArgumentsDiffer {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [
			Hook.action(PostTypes.saved(Task), Tasks.onSave),
			Hook.action(PostTypes.restSaved(Task), Tasks.onSave)
		]
	});
}
