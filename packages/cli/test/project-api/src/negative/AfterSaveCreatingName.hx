package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** An after-save callback that names its flag `creating`, the flag of the REST saved action, which means the opposite. */
final class AfterSaveCreatingName {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [Hook.action(PostTypes.afterSave(Task), Tasks.onSaveCreating)]
	});
}
