package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + size(3));
	}

	static function size(count:Int):Int {
		return Std.int(Math.max(count, 1.5));
	}
}
