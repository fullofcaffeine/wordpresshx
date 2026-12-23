package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + shared());
	}

	/** Haxe adds the element to the one list that both locals name. */
	static function shared():Int {
		final names = ["a"];
		final same = names;
		names.push("b");
		return same.length;
	}
}
