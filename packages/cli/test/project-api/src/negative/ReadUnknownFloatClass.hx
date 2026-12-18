package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A read of a class with a `Float` field, which no post type class has, typed before the declaration. */
final class ReadUnknownFloatClass {
	public static function read(id:Int) {
		return Posts.find(RatioTask, id);
	}

	public static final definition = WordPress.plugin({postTypes: [PostTypes.of(Task)]});
}
