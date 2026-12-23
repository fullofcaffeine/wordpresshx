package semantics;

class Main {
	public static function main():Void {
		Sys.println(text());
	}

	static function text():String {
		final names = ["a", "b"];
		var text = "";
		for (name in names) {
			names.reverse();
			text += name;
		}
		return text;
	}
}
