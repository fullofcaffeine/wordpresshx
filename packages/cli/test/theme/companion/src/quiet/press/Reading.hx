package quiet.press;

/** How long a comment is. The theme's class of this name has none of these functions, and this one none of the theme's. */
final class Reading {
	public static function words(text:String):String {
		return text.split(" ").length + " words";
	}
}
