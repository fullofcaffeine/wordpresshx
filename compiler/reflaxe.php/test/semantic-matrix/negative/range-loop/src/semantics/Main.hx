package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(2));
	}

	static function label(count:Int):String {
		var sum = 0;
		for (index in 0...count) {
			sum = sum + index;
		}
		return Std.string(sum);
	}
}
