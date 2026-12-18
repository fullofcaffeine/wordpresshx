package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** A term filter with a field that it does not take. */
final class ReadTermExtraField {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		taxonomies: [Taxonomies.of(Topic, {postTypes: [Task]})]
	});

	public static function read() {
		return Posts.list(Task, {term: {taxonomy: Topic, slug: "x", parent: 1}});
	}
}
