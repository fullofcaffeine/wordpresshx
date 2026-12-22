final class Shout {
	static var shouts = 0;

	public static function shout(text:String):String {
		shouts++;
		return text.toUpperCase();
	}
}
