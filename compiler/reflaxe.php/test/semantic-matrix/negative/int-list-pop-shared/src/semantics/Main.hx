package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + count());
	}

	static function count():Int {
		final sizes = [1, 2];
		final same = sizes;
		sizes.pop();
		return same.length;
	}
}
