package negative;

/** Sanitize callbacks shared by the settings negative fixtures. */
final class NegativeSettings {
	public static function cleanText(value:String):String {
		return value;
	}

	public static function keepShout(value:Bool):Bool {
		return value;
	}

	public static function cleanCount(value:Int):Int {
		return value;
	}

	public static function maybeText(value:Null<String>):String {
		return value == null ? "" : value;
	}

	public static function __trim(value:String):String {
		return StringTools.trim(value);
	}

	public static function isLong(value:String):Bool {
		return value.length > 10;
	}
}
