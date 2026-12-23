package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + kept(false));
	}

	static function kept(first:Bool):Int {
		final left = ["a"];
		final right = ["b"];
		final chosen = first ? left : right;
		right.push("c");
		return chosen.length;
	}
}
