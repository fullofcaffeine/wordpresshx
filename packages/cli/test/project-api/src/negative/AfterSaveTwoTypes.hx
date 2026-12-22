package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** One callback on the actions after every save of two post types, at one priority. */
final class AfterSaveTwoTypes {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [
			Hook.action(PostTypes.afterSave(Task), Tasks.onAfterSave),
			Hook.action(PostTypes.afterSave(Post), Tasks.onAfterSave)
		]
	});
}
