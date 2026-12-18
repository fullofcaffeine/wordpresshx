package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A read of a class that `postTypes` does not declare, typed after the declaration. */
final class ReadUnknownTypeAfter {
	public static final definition = WordPress.plugin({postTypes: [PostTypes.of(Task)]});

	public static function read(id:Int) {
		return Posts.find(Job, id);
	}
}
