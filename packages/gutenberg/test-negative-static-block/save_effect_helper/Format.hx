final class Format {
	static final seen = new Map<String, Int>();

	public static function label(text:String):String {
		return text.toUpperCase() + count(text);
	}

	static function count(text:String):String {
		final next = (seen.exists(text) ? seen.get(text) : 0) + 1;
		seen.set(text, next);
		return " #" + next;
	}
}
