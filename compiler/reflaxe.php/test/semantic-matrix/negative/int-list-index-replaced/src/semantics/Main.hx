package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + second(1));
	}

	/** The second pass reads the shorter list. */
	static function second(passes:Int):Int {
		var sizes = [1, 2];
		var total = 0;
		for (_ in 0...passes) {
			total += sizes[1];
			sizes = [3];
		}
		return total;
	}
}
