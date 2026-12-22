package semantics;

class Main {
	public static function main():Void {
		Sys.println(label());
	}

	/** Haxe's loop reaches the element that its body adds; PHP's foreach would not. */
	static function label():String {
		final sizes = [1, 2];
		var text = "";
		for (size in sizes) {
			if (size == 1) {
				sizes.push(5);
			}
			text += size;
		}
		return text;
	}
}
