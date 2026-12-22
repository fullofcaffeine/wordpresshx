package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(1));
	}

	/** Haxe's optimizer decides whether the second element is read before or after the first pass. */
	static function label(count:Int):String {
		var text = "";
		for (size in [count, count + 1]) {
			count += 10;
			text += size + ";";
		}
		return text;
	}
}
