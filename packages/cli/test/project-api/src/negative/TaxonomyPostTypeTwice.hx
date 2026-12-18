package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy attached to one post type twice. */
final class TaxonomyPostTypeTwice {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic, {postTypes: [Post, Post]})]
	});
}
