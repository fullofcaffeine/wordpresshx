package library;

/** Text helpers that PHP code calls directly: the library has no main class. */
class Labels {
	/** Calls another library class, and builds text from an Int. */
	public static function badge(label:String, count:Int):String {
		return "[" + label + ": " + Std.string(Counter.next(count)) + "]";
	}

	/** Uses the String runtime helper: Haxe counts Unicode scalar values. */
	public static function measured(label:String):String {
		return label + " has " + Std.string(label.length) + " characters";
	}
}
