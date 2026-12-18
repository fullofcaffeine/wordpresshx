package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy without post types. */
final class TaxonomyWithoutPostTypes {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic)]
	});
}
