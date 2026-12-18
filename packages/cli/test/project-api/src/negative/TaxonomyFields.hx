package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class TaxonomyFields {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(FieldTopic, {postTypes: [Post]})]
	});
}
