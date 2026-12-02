package semantics;

class Main {
	public static function main():Void {
		Sys.println(Text.label("unused"));
	}
}

class Text {
	public static function label(value:String):String {
		return value;
	}

	public static function pair(value:String):Array<String> {
		return [value, value];
	}
}
