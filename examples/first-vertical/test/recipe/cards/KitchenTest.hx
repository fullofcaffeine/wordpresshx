package recipe.cards;

/**
	`wphx test` (`npm test`) runs each public static function here on the Haxe
	interpreter. A test fails when it throws. The plugin runs the same methods
	as PHP in WordPress.
**/
final class KitchenTest {
	public static function convertRoundsToWholeOunces():Void {
		equal(9, Kitchen.convert(250).ounces);
		equal(35, Kitchen.convert(1000).ounces);
		equal(250, Kitchen.convert(250).grams);
	}

	public static function labelRecipeChangesOnlyRecipeTitles():Void {
		equal("Lemon pancakes (recipe)", Kitchen.labelRecipe("Recipe: Lemon pancakes"));
		equal("Pancake tips", Kitchen.labelRecipe("Pancake tips"));
	}

	public static function cleanFooterKeepsSixtyCharactersWithoutEdgeSpaces():Void {
		equal("Serves four", Kitchen.cleanFooter("  Serves four  "));
		final long = StringTools.lpad("", "a", 70);
		equal(60, Kitchen.cleanFooter(long).length);
		equal(Kitchen.cleanFooter(long), Kitchen.cleanFooter(Kitchen.cleanFooter(long)));
	}

	static function equal<T>(expected:T, actual:T):Void {
		if (expected != actual) {
			throw new haxe.Exception("expected " + Std.string(expected) + ", got " + Std.string(actual));
		}
	}
}
