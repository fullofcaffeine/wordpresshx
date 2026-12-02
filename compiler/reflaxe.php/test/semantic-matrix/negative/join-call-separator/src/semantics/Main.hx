package semantics;

class Main {
	public static function main():Void {
		Sys.println(Text.joined(["a", "b"]));
	}
}

class Text {
	public static function joined(values:Array<String>):String {
		return values.join(separator("-"));
	}

	public static function separator(value:String):String {
		Sys.println("separator");
		return value;
	}
}
