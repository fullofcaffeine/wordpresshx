package semantics;

class Main {
	public static function main():Void {
		Sys.println(label("m"));
	}

	/** The body of an arrow function is a block used as a value. */
	static function label(mark:String):String {
		final marked = (name:String) -> {
			var text:String;
			do {
				if (name == "b") {
					break;
				}
				text = mark;
			} while (false);
			return text;
		};
		return marked("a") + marked("b");
	}
}
