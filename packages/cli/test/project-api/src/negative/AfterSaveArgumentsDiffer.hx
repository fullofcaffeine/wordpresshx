package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** One callback with a flag on the saved action and on the action after every save, which checks the post's type. */
final class AfterSaveArgumentsDiffer {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [
			Hook.action(PostTypes.saved(Task), Tasks.onSaveFlag),
			Hook.action(PostTypes.afterSave(Task), Tasks.onSaveFlag)
		]
	});
}
