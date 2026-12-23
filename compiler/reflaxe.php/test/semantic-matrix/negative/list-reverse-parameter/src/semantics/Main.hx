package semantics;

class Main {
	public static function main():Void {
		Sys.println(text(["a", "b"]));
	}

	static function text(names:Array<String>):String {
		names.reverse();
		return names.join("");
	}
}
