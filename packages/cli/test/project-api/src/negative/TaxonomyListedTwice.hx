package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** One taxonomy class listed twice. */
final class TaxonomyListedTwice {
	public static final definition = WordPress.plugin({
		taxonomies: [
			Taxonomies.of(Topic, {postTypes: [Post]}),
			Taxonomies.of(Topic, {postTypes: [Page]})
		]
	});
}
