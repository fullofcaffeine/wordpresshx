package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A REST saved callback that names its flag `update`, the flag of the saved action, which means the opposite. */
final class RestSavedUpdateName {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [Hook.action(PostTypes.restSaved(Task), Tasks.onRestSaveUpdate)]
	});
}
