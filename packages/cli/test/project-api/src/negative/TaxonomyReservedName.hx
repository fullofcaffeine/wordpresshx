package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class TaxonomyReservedName {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic, {name: "category", postTypes: [Post]})]
	});
}
