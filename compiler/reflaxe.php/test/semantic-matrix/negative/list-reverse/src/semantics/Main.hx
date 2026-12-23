package semantics;

class Main {
	public static function main():Void {
		Sys.println(text());
	}

	static function text():String {
		final names = ["a", "b"];
		names.reverse();
		return names.join("");
	}
}
