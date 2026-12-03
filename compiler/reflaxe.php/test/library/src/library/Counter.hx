package library;

/** Uses the Int runtime helper: Haxe Int addition wraps at 32 bits. */
class Counter {
	public static function next(value:Int):Int {
		return value + 1;
	}
}
