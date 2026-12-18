package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A meta filter on two fields. */
final class ReadMetaTwo {
	public static final definition = WordPress.plugin({postTypes: [PostTypes.of(Task)]});

	public static function read() {
		return Posts.list(Task, {meta: {due: "", estimate: 2}});
	}
}
