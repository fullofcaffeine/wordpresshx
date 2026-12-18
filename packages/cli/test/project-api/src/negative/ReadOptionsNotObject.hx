package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.PostListOptions;
import wordpresshx.api.Posts;

/** Options that are not an object literal. */
final class ReadOptionsNotObject {
	public static final definition = WordPress.plugin({postTypes: [PostTypes.of(Task)]});

	public static function read(options:PostListOptions) {
		return Posts.list(Task, options);
	}
}
