package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class TaxonomyPostTypeForm {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic, {postTypes: ["post"]})]
	});
}
