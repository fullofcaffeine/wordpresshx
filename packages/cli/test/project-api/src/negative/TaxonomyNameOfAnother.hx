package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** Two taxonomies with one name. */
final class TaxonomyNameOfAnother {
	public static final definition = WordPress.plugin({
		taxonomies: [
			Taxonomies.of(Topic, {name: "ht_topic", postTypes: [Post]}),
			Taxonomies.of(Label, {name: "ht_topic", postTypes: [Page]})
		]
	});
}
