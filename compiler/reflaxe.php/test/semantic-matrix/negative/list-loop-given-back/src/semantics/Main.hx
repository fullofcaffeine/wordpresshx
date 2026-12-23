package semantics;

class Main {
	public static function main():Void {
		Sys.println(text());
	}

	static function given(names:Array<String>):Array<String> {
		return names;
	}

	/** The loop goes over the list that it adds to. */
	static function text():String {
		final names = ["a"];
		var text = "";
		for (name in given(names)) {
			text += name;
			if (names.length < 3) {
				names.push(name + "b");
			}
		}
		return text;
	}
}
