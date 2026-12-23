package semantics;

class Main {
	public static function main():Void {
		Sys.println(text());
	}

	static function text():String {
		final names = ["a", "b", "c"].slice(1);
		final same = names;
		names.reverse();
		return same.join("");
	}
}
