package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy's singular name with a space at its start. */
final class TaxonomyDisplayText {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic, {singular: " Topic", postTypes: [Post]})]
	});
}
