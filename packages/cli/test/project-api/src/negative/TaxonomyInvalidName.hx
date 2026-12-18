package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class TaxonomyInvalidName {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic, {name: "Topic-Name", postTypes: [Post]})]
	});
}
