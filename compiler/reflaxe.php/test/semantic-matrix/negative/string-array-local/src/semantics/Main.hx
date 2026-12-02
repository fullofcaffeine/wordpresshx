package semantics;

class Main {
	public static function main():Void {
		final values = ["a", "b"];
		Sys.println(Text.joined(values));
	}
}

class Text {
	public static function joined(values:Array<String>):String {
		return values.join(",");
	}
}
