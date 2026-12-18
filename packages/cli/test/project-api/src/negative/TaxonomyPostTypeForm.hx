package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy's post type written as a string. */
final class TaxonomyPostTypeForm {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic, {postTypes: ["post"]})]
	});
}
