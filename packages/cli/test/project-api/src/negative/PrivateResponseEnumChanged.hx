package negative;

enum abstract Shade(String) {
	final Light = "light";
	final Dark = "dark";
}

/**
	Compiled with a planned answer whose enum abstract has only the constant
	"light" (wordpress-hx-private-responses): a rewritten plan that changes the
	constants the REST adapter compares each value with. The adapter would
	refuse every Dark answer.
**/
final class PrivateResponseEnumChanged {
	public static function shades():Array<Shade> {
		return [Light, Dark];
	}
}
