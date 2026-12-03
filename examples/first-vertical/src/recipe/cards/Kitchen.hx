package recipe.cards;

/** The answer of the public conversion route, sent as a JSON object. */
typedef Conversion = {
	final grams:Int;
	final ounces:Int;
}

/** The answer of the editors-only status route. */
typedef KitchenStatus = {
	final open:Bool;
}

/**
	The plugin's hook callbacks, route handlers and setting sanitizers. wphx
	compiles this class to PHP and calls each method from generated WordPress
	adapters that check the argument types first.
**/
final class Kitchen {
	static inline final RECIPE_PREFIX = "Recipe: ";
	static inline final GRAMS_PER_OUNCE = 28.349523125;
	static inline final FOOTER_LENGTH = 60;

	static var opened = false;

	/** `init`: WordPress has loaded every plugin, so the kitchen opens for this request. */
	public static function open():Void {
		opened = true;
	}

	/** `the_title`: "Recipe: Lemon pancakes" reads "Lemon pancakes (recipe)"; other titles stay as they are. */
	public static function labelRecipe(title:String):String {
		return StringTools.startsWith(title, RECIPE_PREFIX) ? title.substr(RECIPE_PREFIX.length) + " (recipe)" : title;
	}

	/** `GET /recipe-cards/v1/convert/<grams>`, public: grams to whole ounces. */
	public static function convert(grams:Int):Conversion {
		return {grams: grams, ounces: Math.round(grams / GRAMS_PER_OUNCE)};
	}

	/** `GET /recipe-cards/v1/kitchen`, for users who can edit posts: whether `init` ran in this request. */
	public static function status():KitchenStatus {
		return {open: opened};
	}

	/** The card footer setting: at most 60 characters, without edge spaces. Applying it twice gives the same text. */
	public static function cleanFooter(value:String):String {
		return StringTools.trim(value.substr(0, FOOTER_LENGTH));
	}

	/** The cooking-time checkbox stores what the editor chose. */
	public static function keepShowTime(value:Bool):Bool {
		return value;
	}
}
