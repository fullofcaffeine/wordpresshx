package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** The action after every save registered as a filter. */
final class AfterSaveAsFilter {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [Hook.filter(PostTypes.afterSave(Task), Tasks.onAfterSave)]
	});
}
