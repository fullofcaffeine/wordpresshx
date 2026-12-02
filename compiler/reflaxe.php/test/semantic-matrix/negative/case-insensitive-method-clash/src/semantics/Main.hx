package semantics;

class Main {
	static function label(text:String):String {
		return "lower:" + text;
	}

	static function Label(text:String):String {
		return "upper:" + text;
	}

	public static function main():Void {
		Sys.println(label("a"));
		Sys.println(Label("b"));
	}
}
