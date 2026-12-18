package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** Two taxonomy classes with one URL slug. */
final class TaxonomySlugOfAnother {
	public static final definition = WordPress.plugin({
		taxonomies: [
			Taxonomies.of(Topic, {postTypes: [Post]}),
			Taxonomies.of(negative.content.other.Topic, {name: "ht_other_topic", postTypes: [Page]})
		]
	});
}
