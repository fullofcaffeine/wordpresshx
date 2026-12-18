package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy class whose URL slug WordPress uses itself. */
final class TaxonomyReservedSlug {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(Author, {name: "ht_author", postTypes: [Post]})]
	});
}
