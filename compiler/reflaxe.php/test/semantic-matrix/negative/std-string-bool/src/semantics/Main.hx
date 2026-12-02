package semantics;

class Main {
	public static function main():Void {
		Sys.println(Text.flag(true));
	}
}

class Text {
	public static function flag(value:Bool):String {
		return "flag " + Std.string(value);
	}
}
