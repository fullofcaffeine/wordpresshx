package semantics;

class Main {
	public static function main():Void {
		Sys.println(text(["a"]));
	}

	static function text(names:Array<String>):String {
		var text = "";
		do {
			text += names[0];
		} while (names.length > 0 && text.length < 3);
		return text;
	}
}
