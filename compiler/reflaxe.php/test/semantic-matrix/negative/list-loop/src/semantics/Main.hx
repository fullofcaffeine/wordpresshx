package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(["a", "b"]));
	}

	static function label(names:Array<String>):String {
		var text = "";
		for (name in names) {
			text += name;
		}
		return text;
	}
}
