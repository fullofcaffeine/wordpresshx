package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A URL slug that ends in a hyphen. */
final class TaxonomyUrlSlugInvalid {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		taxonomies: [Taxonomies.of(Topic, {urlSlug: "topics-", postTypes: [Task]})]
	});
}
