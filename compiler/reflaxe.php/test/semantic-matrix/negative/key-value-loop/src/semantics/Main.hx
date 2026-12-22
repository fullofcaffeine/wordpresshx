package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(["a", "b"]));
	}

	static function label(names:Array<String>):String {
		var text = "";
		for (index => name in names) {
			text += index + name;
		}
		return text;
	}
}
