package fixture.content;

/** The sanitize methods of the task meta, each of which gives its own result back unchanged, and save callbacks. */
final class Tasks {
	public static function cleanDue(value:String):String {
		return StringTools.trim(value);
	}

	public static function clampEstimate(value:Int):Int {
		return value < 0 ? 0 : value;
	}

	public static function onSave(postId:Int):Void {}

	public static function noteSave(postId:Int, update:Bool):Void {}

	public static function onRestSave(postId:Int, creating:Bool):Void {}

	public static function onAfterSave(postId:Int, update:Bool):Void {}

	public static function countPostSave():Void {}

	public static function onAnySave(postId:Int):Void {}

	public static function keepState(value:State):State {
		return value == State.Done ? State.Open : value;
	}
}
