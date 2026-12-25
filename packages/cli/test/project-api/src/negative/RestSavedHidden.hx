package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** No REST request saves a post of a hidden type. */
final class RestSavedHidden {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {hiddenFromVisitors: true})],
		hooks: [Hook.action(PostTypes.restSaved(Task), Tasks.onRestSave)]
	});
}
