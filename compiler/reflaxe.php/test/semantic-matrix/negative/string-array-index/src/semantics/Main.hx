package semantics;

class Main {
	public static function main():Void {
		Sys.println(Text.first(["a"]));
	}
}

class Text {
	public static function first(values:Array<String>):String {
		return values[0];
	}
}
