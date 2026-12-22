package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + sizes(1));
	}

	static function sizes(count:Int):Int {
		final values = switch (count) {
			case 1: [1];
			case 2: [4];
			case _: [1, 2, 3];
		};
		return values[2];
	}
}
