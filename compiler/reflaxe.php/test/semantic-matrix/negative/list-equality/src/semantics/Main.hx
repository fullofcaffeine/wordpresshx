package semantics;

class Main {
	public static function main():Void {
		Sys.println(same(["a"], ["a"]) ? "same" : "other");
	}

	/** Haxe asks whether both are one list, and PHP whether they hold the same. */
	static function same(left:Array<String>, right:Array<String>):Bool {
		return left == right;
	}
}
