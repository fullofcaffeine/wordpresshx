package semantics;

class Main {
	public static function main():Void {
		Sys.println(Text.label("ratio", 0.5));
	}
}

class Text {
	public static function label(name:String, ratio:Float):String {
		return name;
	}
}
