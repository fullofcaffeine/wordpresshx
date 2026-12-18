package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class TaxonomyWithoutPostTypes {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic)]
	});
}
