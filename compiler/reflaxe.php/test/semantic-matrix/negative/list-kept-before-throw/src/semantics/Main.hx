package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + kept());
	}

	/** The handler runs after the assignment or before it. */
	static function kept():Int {
		final names = ["a"];
		var last = ["k"];
		try {
			last = names;
			throw new haxe.Exception("stop");
		} catch (error:haxe.Exception) {
			names.push("b");
		}
		return last.length;
	}
}
