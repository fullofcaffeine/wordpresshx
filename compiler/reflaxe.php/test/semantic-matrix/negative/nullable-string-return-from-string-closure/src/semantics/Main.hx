package semantics;

/**
	A closure declared String returns a Null<String> value. The PHP closure is
	declared `string`, so the same rule as for methods applies.
**/
class Main {
	public static function main():Void {
		final suffix = "!";
		final shout = function(text:String):String {
			final missing:Null<String> = null;
			if (text == suffix) {
				return missing;
			} else {
				return text + suffix;
			}
		};
		Sys.println("nullable-string-return-from-string-closure:stock-pass");
	}
}
