package differential;

/**
	Uses a typed native PHP function that returns String as a value: as a
	local's initial value, on either side of a concatenation, as an argument
	to itself, as the argument of Sys.println, and as a return value.
**/
class Main {
	public static function main():Void {
		final shout:String = Native.upper("quiet");
		Sys.println(shout);
		Sys.println("[" + Native.upper("a" + "b") + "]");
		Sys.println(wrap("mixed Case"));
		Sys.println(Native.upper(Native.upper("twice")) + "-" + Native.upper(shout));
	}

	static function wrap(value:String):String {
		return "<" + Native.upper(value) + ">";
	}
}
