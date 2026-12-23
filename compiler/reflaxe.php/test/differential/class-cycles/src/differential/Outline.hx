package differential;

/** Calls Row, which calls Cell, which calls Outline again. **/
final class Outline {
	public static function list(names:Array<String>, depth:Int):String {
		var text = "(" + depth;
		for (name in names) {
			text += Row.show(name, depth);
		}
		return text + ")";
	}

	public static function mark(text:String):String {
		return Main.marked("*" + text + "*");
	}
}
