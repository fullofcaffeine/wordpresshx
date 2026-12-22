package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(["a", "b"]));
	}

	/** Haxe shows null for "b"; PHP would show the 5 of the pass before it. */
	static function label(names:Array<String>):String {
		var text = "";
		for (name in names) {
			var size:Int;
			do {
				if (name == "b") {
					break;
				}
				size = 5;
			} while (false);
			text += size;
		}
		return text;
	}
}
