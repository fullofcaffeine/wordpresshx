final class Palette {
	static var reads = 0;

	public static var current(get, never):String;

	static function get_current():String {
		reads++;
		return "light";
	}
}
