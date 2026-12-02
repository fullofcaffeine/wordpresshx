package semantics;

class Main {
	public static function main():Void {
		Sys.println(Text.marked(["a"], "x"));
	}
}

class Text {
	public static function marked(values:Array<String>, mark:String):String {
		final missing:Null<String> = null;
		return [for (value in values) missing == null ? value : mark].join("");
	}
}
