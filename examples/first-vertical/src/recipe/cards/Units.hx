package recipe.cards;

/**
	Grams and ounces. This class needs neither WordPress nor a browser, so the
	conversion route runs it as PHP and the ingredient block as JavaScript.
**/
final class Units {
	static inline final GRAMS_PER_OUNCE = 28.349523125;

	/** Grams in whole ounces. */
	public static function ounces(grams:Int):Int {
		return Math.round(grams / GRAMS_PER_OUNCE);
	}

	/** A line of an ingredients list: "250 g flour (9 oz)", "5 g yeast" for less than half an ounce, or "salt" without a weight. */
	public static function line(ingredient:Ingredient):String {
		if (ingredient.grams <= 0) {
			return ingredient.name;
		}
		final metric = '${ingredient.grams} g ${ingredient.name}';
		final ounces = ounces(ingredient.grams);
		return ounces == 0 ? metric : '$metric ($ounces oz)';
	}
}
