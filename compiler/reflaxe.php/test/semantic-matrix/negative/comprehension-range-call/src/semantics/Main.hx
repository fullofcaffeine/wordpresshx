package semantics;

class Main {
	public static function main():Void {
		Sys.println(dots(3));
	}

	static function dots(count:Int):String {
		return [for (index in 0...last(count)) "."].join("");
	}

	static function last(count:Int):Int {
		Sys.println("asked");
		return count;
	}
}
