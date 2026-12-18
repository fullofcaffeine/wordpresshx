package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A term filter on a taxonomy of core's posts only, in a read of tasks typed before the declaration. */
final class ReadTermUnattachedBefore {
	public static function read() {
		return Posts.list(Task, {term: {taxonomy: Topic, slug: "x"}});
	}

	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		taxonomies: [Taxonomies.of(Topic, {postTypes: [Post]})]
	});
}
