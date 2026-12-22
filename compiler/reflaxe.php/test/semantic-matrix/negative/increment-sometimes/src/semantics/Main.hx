package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(2));
	}

	static function label(count:Int):String {
		final both = count > 1 && count++ > 2;
		return (both ? "both " : "one ") + count;
	}
}
