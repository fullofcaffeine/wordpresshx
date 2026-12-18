package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy's post types that are not an array literal. */
final class TaxonomyPostTypesNotList {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic, {postTypes: Post})]
	});
}
