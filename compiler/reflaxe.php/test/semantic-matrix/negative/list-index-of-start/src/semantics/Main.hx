package semantics;

class Main {
	public static function main():Void {
		Sys.println(text("a-b-c"));
	}

	static function text(value:String):String {
		return "" + value.indexOf("-", 2);
	}
}
