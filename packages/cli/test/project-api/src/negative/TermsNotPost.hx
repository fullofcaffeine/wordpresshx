package negative;

import negative.content.*;
import wordpresshx.WordPress;
import wordpresshx.api.Terms;

/** The terms of a record that no read returned. */
final class TermsNotPost {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		taxonomies: [Taxonomies.of(Topic, {postTypes: [Task]})]
	});

	public static function read() {
		return Terms.forPost(Topic, {id: 3});
	}
}
