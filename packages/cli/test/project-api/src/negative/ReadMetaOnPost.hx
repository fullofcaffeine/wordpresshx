package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A meta filter on core's posts, which have no post meta of the plugin. */
final class ReadMetaOnPost {
	public static final definition = WordPress.plugin({postTypes: [PostTypes.of(Task)]});

	public static function read() {
		return Posts.list(Post, {meta: {due: ""}});
	}
}
