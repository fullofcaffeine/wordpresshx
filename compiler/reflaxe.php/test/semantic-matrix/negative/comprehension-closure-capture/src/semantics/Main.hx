package semantics;

class Main {
	public static function main():Void {
		Sys.println(Render.wrapped(["a"], "x"));
	}
}

class Render {
	public static function wrapped(values:Array<String>, mark:String):String {
		final wrap = function(text:String):String {
			return text + mark;
		};
		return [for (value in values) wrap(value)].join("");
	}
}
