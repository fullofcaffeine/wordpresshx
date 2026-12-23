package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + kept(true));
	}

	static function kept(first:Bool):Int {
		final left = ["a"];
		final right = ["b"];
		final chosen = first ? left : right;
		chosen.push("c");
		return left.length;
	}
}
