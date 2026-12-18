package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A read of a class that `postTypes` does not declare, typed before the declaration. */
final class ReadUnknownType {
	public static function read(id:Int) {
		return Posts.find(Job, id);
	}

	public static final definition = WordPress.plugin({postTypes: [PostTypes.of(Task)]});
}
