package semantics;

@:haxe.warning("-WVarInit")
class Main {
	public static function main():Void {
		Sys.println(label("a"));
	}

	/** Haxe only warns that `mark` may have no value; in PHP it would be an undefined variable. */
	static function label(text:String):String {
		var mark:String;
		final marked = (before:String) -> before + mark;
		return text;
	}
}
