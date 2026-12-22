package negative;

import negative.content.*;
import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

/** One callback on wp_after_insert_post for every post type and on the action after every save of one. */
final class AfterSaveCoreHooks {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [
			Hook.action(CoreHooks.wpAfterInsertPost, Tasks.onSave),
			Hook.action(PostTypes.afterSave(Task), Tasks.onSave)
		]
	});
}
