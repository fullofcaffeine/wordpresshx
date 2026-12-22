package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** An after-save callback with a parameter after the update flag. */
final class AfterSaveTooMany {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [Hook.action(PostTypes.afterSave(Task), Tasks.onSaveMore)]
	});
}
