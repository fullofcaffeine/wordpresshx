package semantics;

class Main {
	public static function main():Void {
		Sys.println(text());
	}

	/** Haxe reads the second name from the new list. */
	static function text():String {
		var names = ["a", "b"];
		var text = "";
		for (name in names) {
			text += name;
			names = ["c", "d"];
		}
		return text;
	}
}
