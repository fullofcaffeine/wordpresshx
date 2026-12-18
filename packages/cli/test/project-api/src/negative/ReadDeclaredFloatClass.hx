package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A read of a declared post type class with a `Float` field, typed before the declaration, which reports the field. */
final class ReadDeclaredFloatClass {
	public static function read(id:Int) {
		return Posts.find(RatioTask, id);
	}

	public static final definition = WordPress.plugin({postTypes: [PostTypes.of(RatioTask, {name: "ht_task"})]});
}
