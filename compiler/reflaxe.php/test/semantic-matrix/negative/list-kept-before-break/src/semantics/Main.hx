package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + kept());
	}

	/** On the way out through `break`, `last` names the same list as `names`. */
	static function kept():Int {
		var names = ["a"];
		var last:Array<String> = [];
		for (index in 0...3) {
			if (index == 1) {
				last = names;
				break;
			}
			names = ["b"];
		}
		names.push("c");
		return last.length;
	}
}
