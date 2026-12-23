package differential;

/**
	Classes in files of their own that call each other: two that share a
	recursion, three in a ring, an object and the class that makes it, and a
	helper that calls the main class. PHP loads one file after the other, so
	each of these cycles has a class whose file loads before the ones it
	calls.
**/
final class Main {
	public static function main():Void {
		for (count in [0, 1, 7, 10, -1]) {
			Sys.println(count + (Even.holds(count) ? " even" : " odd") + (Odd.holds(count) ? " odd" : " even"));
		}
		Sys.println(Outline.list(["one", "", "two 🚀"], 0));
		Sys.println(Outline.list([], 2));
		Sys.println(new Badge("new").text(2));
		Sys.println(marked("main"));
	}

	public static function marked(text:String):String {
		return text.length > 6 ? text : Outline.mark(text);
	}
}
