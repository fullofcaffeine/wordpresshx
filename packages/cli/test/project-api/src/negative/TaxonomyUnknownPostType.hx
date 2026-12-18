package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class TaxonomyUnknownPostType {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic, {postTypes: [Job]})]
	});
}
