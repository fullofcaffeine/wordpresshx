package differential;

/**
	Passes Int values to typed native PHP functions: literals, locals,
	negative values, Int arithmetic, the result of an Int method, and Int
	arguments mixed with String ones, in a statement and as values.
**/
class Main {
	public static function main():Void {
		final times = 3;
		Sys.println(Native.repeat("ab", times));
		Sys.println(Native.repeat("-", times + 2));
		Sys.println(Native.slice("abcdef", 1, times));
		Sys.println(Native.formatInt("%1$d items", times * 4));
		Sys.println(Native.formatInt("%1$d%%", -7));
		Sys.println(Native.formatPair("%1$s: %2$d", "count", twice(21)));
		Sys.println(label(0));
		Sys.println("[" + Native.repeat("x", 2) + "]");
	}

	static function twice(value:Int):Int {
		return value * 2;
	}

	static function label(count:Int):String {
		return Native.formatPair("%1$s=%2$d", "zero", count);
	}
}
