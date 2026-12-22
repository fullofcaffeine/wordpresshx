package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(true));
	}

	static function label(wide:Bool):String {
		return Std.string(wide ? 2 : 1);
	}
}
