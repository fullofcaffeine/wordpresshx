package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** One callback on the action after every save of one post type twice, at one priority. */
final class AfterSaveTwice {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [
			Hook.action(PostTypes.afterSave(Task), Tasks.onAfterSave),
			Hook.action(PostTypes.afterSave(Task), Tasks.onAfterSave)
		]
	});
}
