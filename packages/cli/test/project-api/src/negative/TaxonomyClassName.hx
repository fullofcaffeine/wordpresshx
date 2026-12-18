package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy class whose name has two capitals in a row. */
final class TaxonomyClassName {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(HTTPTopic, {name: "ht_http_topic", postTypes: [Post]})]
	});
}
