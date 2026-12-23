package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + shared());
	}

	/** `chosen` returns the list it was given, so both locals name one list. */
	static function shared():Int {
		final names = ["a"];
		final same = chosen(names, []);
		names.push("b");
		return same.length;
	}

	static function chosen(left:Array<String>, right:Array<String>):Array<String> {
		return left.length > 0 ? left : right;
	}
}
