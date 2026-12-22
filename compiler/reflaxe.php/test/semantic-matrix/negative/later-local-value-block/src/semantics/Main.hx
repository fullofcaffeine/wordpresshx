package semantics;

class Main {
	public static function main():Void {
		Sys.println(label("m"));
	}

	/** Haxe shows null in the second pass; PHP would show the 5 of the first. */
	static function label(mark:String):String {
		var text = "";
		for (index in 0...2) {
			final shown = {
				var size:Int;
				do {
					if (index == 1) {
						continue;
					}
					size = 5;
				} while (false);
				mark + size;
			};
			text += shown;
		}
		return text;
	}
}
