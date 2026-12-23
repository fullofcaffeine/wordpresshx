package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + size("4"));
	}

	static function size(text:String):Int {
		return Std.parseInt(text);
	}
}
