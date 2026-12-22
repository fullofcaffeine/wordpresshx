package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(["a", "b"]));
	}

	/** `continue` goes to the condition, which reads a local that has no value yet. */
	static function label(names:Array<String>):String {
		var size:Int;
		do {
			if (names.length == 2) {
				continue;
			}
			size = 5;
		} while (size == 1);
		return "end";
	}
}
