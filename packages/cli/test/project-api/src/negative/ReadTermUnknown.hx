package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A term filter on a class that `taxonomies` does not declare. */
final class ReadTermUnknown {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		taxonomies: [Taxonomies.of(Topic, {postTypes: [Task]})]
	});

	public static function read() {
		return Posts.list(Task, {term: {taxonomy: Label, slug: "x"}});
	}
}
