package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + first());
	}

	static function first():Int {
		final sizes = [1, 2];
		final same = sizes;
		sizes[0] = 5;
		return same[0];
	}
}
