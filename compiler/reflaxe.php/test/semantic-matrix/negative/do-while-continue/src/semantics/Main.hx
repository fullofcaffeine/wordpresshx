package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(3));
	}

	/** Haxe counts down after `continue`; PHP would skip a change at the end of the body. */
	static function label(count:Int):String {
		var text = "";
		do {
			if (count == 2) {
				continue;
			}
			text += count;
		} while (count-- > 0);
		return text;
	}
}
