package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class TaxonomyPostTypeTwice {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic, {postTypes: [Post, Post]})]
	});
}
