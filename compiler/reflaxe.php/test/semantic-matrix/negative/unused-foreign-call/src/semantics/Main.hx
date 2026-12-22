package semantics;

class Main {
	static function label(count:Int, wide:Bool):String {
		return wide ? "wide " + count : "narrow " + count;
	}

	public static function main():Void {
		label(1, true);
		Std.parseInt("1");
		Sys.println(label(2, false));
	}
}
