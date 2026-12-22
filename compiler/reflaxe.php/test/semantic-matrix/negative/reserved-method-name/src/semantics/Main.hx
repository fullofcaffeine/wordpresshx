package semantics;

class Main {
	public static function main():Void {
		Sys.println(__label("two"));
	}

	static function __label(text:String):String {
		return text;
	}
}
