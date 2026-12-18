package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy attached to a class that is not a declared post type. */
final class TaxonomyUnknownPostType {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic, {postTypes: [Job]})]
	});
}
