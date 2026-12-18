package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Posts;
import wordpresshx.api.Terms;

/** The terms of a taxonomy of tasks only, for a core post. */
final class TermsUnattachedRecord {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		taxonomies: [Taxonomies.of(Topic, {postTypes: [Task]})]
	});

	public static function read() {
		return Terms.forPost(Topic, Posts.find(Post, 1));
	}
}
