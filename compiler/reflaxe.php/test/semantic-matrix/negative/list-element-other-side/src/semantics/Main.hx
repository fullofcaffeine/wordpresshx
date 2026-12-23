package semantics;

class Main {
	public static function main():Void {
		Sys.println(text(["a"]));
	}

	static function text(names:Array<String>):String {
		return names.length > 0 || names[0] == "" ? "some" : "none";
	}
}
