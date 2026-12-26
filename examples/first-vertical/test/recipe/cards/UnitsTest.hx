package recipe.cards;

/** The text that the ingredient block stores in a post. `wphx test --targets interp,php,node` runs it as PHP and JavaScript too. */
final class UnitsTest {
	public static function anIngredientHasItsWeightInGramsAndOunces():Void {
		equal("250 g flour (9 oz)", Units.line({name: "flour", grams: 250}));
		equal("5 g yeast", Units.line({name: "yeast", grams: 5}));
	}

	public static function anIngredientWithoutAWeightIsItsName():Void {
		equal("salt", Units.line({name: "salt"}));
		equal("salt", Units.line({name: "salt", grams: -5}));
	}

	static function equal(expected:String, actual:String):Void {
		if (expected != actual) {
			throw new haxe.Exception('expected $expected, got $actual');
		}
	}
}
