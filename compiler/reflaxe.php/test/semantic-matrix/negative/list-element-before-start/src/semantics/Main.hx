package semantics;

class Main {
	public static function main():Void {
		Sys.println(text(["a", "b"], 1));
	}

	static function text(names:Array<String>, place:Int):String {
		return place < names.length ? names[place] : "";
	}
}
