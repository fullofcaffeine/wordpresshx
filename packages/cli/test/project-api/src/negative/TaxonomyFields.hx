package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy class with a field. */
final class TaxonomyFields {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(FieldTopic, {postTypes: [Post]})]
	});
}
