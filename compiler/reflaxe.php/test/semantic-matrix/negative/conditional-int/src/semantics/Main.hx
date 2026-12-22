package semantics;

class Main {
	public static function main():Void {
		Sys.println(Std.string(least(2, 3)));
	}

	static function least(left:Int, right:Int):Int {
		return left < right ? left : right;
	}
}
