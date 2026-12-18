package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class TaxonomyNameTooLong {
	public static final definition = WordPress.plugin({
		taxonomies: [Taxonomies.of(SeasonalIngredientCategory, {postTypes: [Post]})]
	});
}
