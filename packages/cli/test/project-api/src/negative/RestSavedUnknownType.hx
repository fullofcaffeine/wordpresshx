package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** The REST saved action of a class that is not a declared post type. */
final class RestSavedUnknownType {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		hooks: [Hook.action(PostTypes.restSaved(Job), Tasks.onRestSave)]
	});
}
