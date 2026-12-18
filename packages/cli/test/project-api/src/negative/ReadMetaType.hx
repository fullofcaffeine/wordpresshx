package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A meta filter with a value of another type than the field's. */
final class ReadMetaType {
	public static final definition = WordPress.plugin({postTypes: [PostTypes.of(Task)]});

	public static function read() {
		return Posts.list(Task, {meta: {estimate: "2"}});
	}
}
