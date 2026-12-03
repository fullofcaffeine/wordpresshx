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
}
