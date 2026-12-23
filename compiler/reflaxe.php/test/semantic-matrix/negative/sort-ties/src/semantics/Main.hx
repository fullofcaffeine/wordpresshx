package semantics;

class Main {
	public static function main():Void {
		Sys.println(text());
	}

	static function text():String {
		final names = ["pear", "fig"];
		names.sort((a, b) -> a.length - b.length);
		return names.join("");
	}
}
