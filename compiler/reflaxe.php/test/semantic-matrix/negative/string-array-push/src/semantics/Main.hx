package semantics;

class Main {
	public static function main():Void {
		Sys.println(Text.appended(["a"], "b"));
	}
}

class Text {
	public static function appended(values:Array<String>, value:String):String {
		values.push(value);
		return values.join(",");
	}
}
