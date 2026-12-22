package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** The action after every save of a class that is not a declared post type. */
final class AfterSaveUnknownType {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [Hook.action(PostTypes.afterSave(Job), Tasks.onAfterSave)]
	});
}
