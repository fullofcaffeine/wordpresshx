package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(2));
	}

	static function label(count:Int):String {
		var next = count;
		return Std.string(next++);
	}
}
