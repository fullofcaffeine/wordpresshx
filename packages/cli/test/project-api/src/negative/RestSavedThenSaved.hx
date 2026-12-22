package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** One callback on the REST saved action and then on the saved action. */
final class RestSavedThenSaved {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [
			Hook.action(PostTypes.restSaved(Task), Tasks.onSave),
			Hook.action(PostTypes.saved(Task), Tasks.onSave)
		]
	});
}
