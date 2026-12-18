package fixture.content;

/** The sanitize methods of the task meta, each of which gives its own result back unchanged, and a save callback. */
final class Tasks {
	public static function cleanDue(value:String):String {
		return StringTools.trim(value);
	}

	public static function clampEstimate(value:Int):Int {
		return value < 0 ? 0 : value;
	}

	public static function onSave(postId:Int):Void {}
}
