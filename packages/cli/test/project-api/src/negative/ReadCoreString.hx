package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** Core's pages named by string. */
final class ReadCoreString {
	public static final definition = WordPress.plugin({postTypes: [PostTypes.of(Task)]});

	public static function read(id:Int) {
		return Posts.find("page", id);
	}
}
