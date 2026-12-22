package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** One callback with a flag on the REST saved action and on the action after every save, whose flags mean the opposite. */
final class AfterSaveRestArgumentsDiffer {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [
			Hook.action(PostTypes.restSaved(Task), Tasks.onSaveFlag),
			Hook.action(PostTypes.afterSave(Task), Tasks.onSaveFlag)
		]
	});
}
