package semantics;

class Main {
	public static function main():Void {
		Sys.println(text(["a", "b"]));
	}

	static function text(names:Array<String>):String {
		return [for (name in names) if (say(name) != "") say(name)].join("");
	}

	static function say(value:String):String {
		Sys.println(value);
		return value;
	}
}
