package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + shared());
	}

	static inline function given(names:Array<String>):Array<String> {
		return names;
	}

	static function shared():Int {
		final names = ["a"];
		final same = given(names);
		names.push("b");
		return same.length;
	}
}
