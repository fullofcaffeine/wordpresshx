package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** An activation callback that is also a callback of the action after every save, whose adapter needs the post. */
final class AfterSaveLifecycle {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [Hook.action(PostTypes.afterSave(Task), Tasks.rebuild)],
		onActivate: Tasks.rebuild
	});
}
