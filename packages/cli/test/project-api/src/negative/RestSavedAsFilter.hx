package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** The REST saved action registered as a filter. */
final class RestSavedAsFilter {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [Hook.filter(PostTypes.restSaved(Task), Tasks.onRestSave)]
	});
}
