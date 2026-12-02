package semantics;

/**
	A method declared String returns a Null<String> value. Haxe returns null;
	the PHP method is declared `string`, so PHP would throw TypeError. The
	build must stop at the returned value.
**/
class Main {
	static function label(seed:String):String {
		final missing:Null<String> = null;
		return missing;
	}

	public static function main():Void {
		Sys.println("nullable-string-return-from-string-method:stock-pass");
	}
}
