package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A meta filter that is not an object literal. */
final class ReadMetaNotObject {
	public static final definition = WordPress.plugin({postTypes: [PostTypes.of(Task)]});

	public static function read() {
		final filter = {due: ""};
		return Posts.list(Task, {meta: filter});
	}
}
