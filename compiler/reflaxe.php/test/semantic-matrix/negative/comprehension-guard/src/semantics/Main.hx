package semantics;

class Main {
	public static function main():Void {
		Sys.println(Text.nonEmpty(["a", "", "b"]));
	}
}

class Text {
	public static function nonEmpty(values:Array<String>):String {
		return [for (value in values) if (value != "") value].join(",");
	}
}
