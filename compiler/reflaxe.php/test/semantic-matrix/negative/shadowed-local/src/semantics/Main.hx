package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(2));
	}

	static function label(count:Int):String {
		final size = count;
		if (count > 1) {
			final size = 10;
			Sys.println("inner " + size);
		}
		return "" + size;
	}
}
