package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** The saved action of a class that is not a declared post type. */
final class SavedUnknownType {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(PostTypes.saved(Job), Tasks.onSave)]
	});
}
