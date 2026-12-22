package shared;

/**
	A helper outside the markup package. reflaxe.php compiles it into each
	plugin that calls it from markup code, in that plugin's own namespace.
**/
final class Html {
	/** Haxe counts Unicode scalar values, so this uses the String runtime helper. */
	public static function characters(text:String):String {
		return Std.string(text.length);
	}

	/** The number after `value`. An Int is 32 bits in Haxe, so the largest is followed by the smallest. */
	public static function next(value:Int):String {
		return Std.string(successor(value));
	}

	static function successor(value:Int):Int {
		return value + 1;
	}
}
