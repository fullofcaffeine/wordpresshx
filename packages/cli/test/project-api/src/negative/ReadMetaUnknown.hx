package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A meta filter on a field that the post type class does not have. */
final class ReadMetaUnknown {
	public static final definition = WordPress.plugin({postTypes: [PostTypes.of(Task)]});

	public static function read() {
		return Posts.list(Task, {meta: {dew: ""}});
	}
}
