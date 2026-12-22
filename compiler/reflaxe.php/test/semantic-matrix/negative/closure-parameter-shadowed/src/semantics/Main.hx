package semantics;

class Main {
	public static function main():Void {
		Sys.println(wrapped("k"));
	}

	/**
		In PHP the inner `text` would replace the closure's parameter, and the
		closure would return "innerk" for "outerk".
	**/
	static function wrapped(end:String):String {
		final add = function(text:String):String {
			if (text != "") {
				// A local of the block.
				final text = "inner";
				Sys.println(text);
			}
			return text + end;
		};
		return add("outer");
	}
}
