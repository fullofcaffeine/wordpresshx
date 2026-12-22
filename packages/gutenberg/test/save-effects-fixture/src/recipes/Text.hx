package recipes;

/** Text helpers, used as `using recipes.Text`. */
final class Text {
	/** `"chili con carne"` as `"Chili Con Carne"`. */
	public static function titled(text:String):String {
		return [
			for (word in StringTools.trim(text).split(" "))
				if (word != "") word.charAt(0).toUpperCase() + word.substr(1)
		].join(" ");
	}

	/** Lowercase words joined by `-`, as a class name. */
	public static function slug(text:String):String {
		final words = ~/[^a-z0-9]+/g.replace(text.toLowerCase(), "-");
		return StringTools.endsWith(words, "-") ? words.substr(0, words.length - 1) : words;
	}
}
