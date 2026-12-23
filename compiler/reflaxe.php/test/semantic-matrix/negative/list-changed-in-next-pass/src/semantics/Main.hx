package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + kept());
	}

	/** The second pass adds to the list that the first one kept. */
	static function kept():Int {
		final names = ["a"];
		var last:Array<String> = [];
		for (index in 0...2) {
			names.push("b");
			last = names;
		}
		return last.length;
	}
}
