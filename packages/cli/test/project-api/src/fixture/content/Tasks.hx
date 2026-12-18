package fixture.content;

/** The sanitize methods of the task meta; each gives its own result back unchanged. */
final class Tasks {
	public static function cleanDue(value:String):String {
		return StringTools.trim(value);
	}

	public static function clampEstimate(value:Int):Int {
		return value < 0 ? 0 : value;
	}
}
