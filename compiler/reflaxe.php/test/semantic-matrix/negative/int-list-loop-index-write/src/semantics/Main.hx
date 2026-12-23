package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + total());
	}

	static function total():Int {
		final sizes = [1, 2];
		var total = 0;
		for (size in sizes) {
			sizes[1] = 5;
			total += size;
		}
		return total;
	}
}
