package semantics;

class Main {
	public static function main():Void {
		Sys.println(text());
	}

	static function text():String {
		final names = ["a"];
		names[0] = "b";
		return names.join("");
	}
}
