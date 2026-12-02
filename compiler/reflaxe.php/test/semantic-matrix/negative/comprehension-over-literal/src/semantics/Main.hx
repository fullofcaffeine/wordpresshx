package semantics;

class Main {
	public static function main():Void {
		Sys.println(Text.letters("!"));
	}
}

class Text {
	public static function letters(mark:String):String {
		return [for (letter in ["a", "b"]) letter + mark].join("");
	}
}
