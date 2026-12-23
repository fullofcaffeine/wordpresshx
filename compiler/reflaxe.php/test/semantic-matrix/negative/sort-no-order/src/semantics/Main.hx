package semantics;

class Main {
	public static function main():Void {
		Sys.println(text());
	}

	static function text():String {
		final names = ["pear", "fig"];
		names.sort((a, b) -> a > b ? 1 : -1);
		return names.join("");
	}
}
