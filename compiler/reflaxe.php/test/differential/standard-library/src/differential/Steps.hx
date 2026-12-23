package differential;

/** Prints, and says when it runs, so the output also shows the order of calls. **/
final class Steps {
	public static function print(line:String):Void {
		Sys.println(line);
	}

	public static function say(value:String):String {
		print("  step " + value);
		return value;
	}

	public static function list(value:String):Array<String> {
		return say(value).split(",");
	}

	public static function number(value:Int):Int {
		print("  step " + value);
		return value;
	}
}
