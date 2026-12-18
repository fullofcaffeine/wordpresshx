package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy class whose derived name has more than 32 characters. */
final class TaxonomyNameTooLong {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(SeasonalIngredientCategory, {postTypes: [Post]})]
	});
}
