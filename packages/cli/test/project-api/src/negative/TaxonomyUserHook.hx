package negative;

import negative.content.Topic;
import wordpresshx.WordPress;

final class TaxonomyUserHook {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Topic, {name: "user", postTypes: [Post]})]
	});
}
