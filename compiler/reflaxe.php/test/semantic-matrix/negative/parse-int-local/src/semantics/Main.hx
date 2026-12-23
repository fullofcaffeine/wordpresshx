package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + size("4"));
	}

	static function size(text:String):Int {
		final given = Std.parseInt(text);
		return given == null ? 0 : 1;
	}
}
