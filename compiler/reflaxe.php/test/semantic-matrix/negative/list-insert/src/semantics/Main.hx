package semantics;

class Main {
	public static function main():Void {
		Sys.println(text());
	}

	static function text():String {
		final names = ["b"];
		names.insert(0, "a");
		return names.join("");
	}
}
