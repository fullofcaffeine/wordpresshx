package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + kept(true) + kept(false));
	}

	static function kept(same:Bool):Int {
		final names = ["a"];
		var other = ["x"];
		if (same) {
			other = names;
		}
		names.push("b");
		return other.length;
	}
}
