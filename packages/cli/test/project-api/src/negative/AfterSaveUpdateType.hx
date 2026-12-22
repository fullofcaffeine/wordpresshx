package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** An after-save callback whose update flag is a `String`. */
final class AfterSaveUpdateType {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [Hook.action(PostTypes.afterSave(Task), Tasks.onSaveText)]
	});
}
