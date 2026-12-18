package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A status written as a string. */
final class ReadStatusType {
	public static final definition = WordPress.plugin({postTypes: [PostTypes.of(Task)]});

	public static function read() {
		return Posts.list(Task, {status: "draft"});
	}
}
