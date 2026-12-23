package;

/** `from Int` lets the test give a number that is no constant, as an extern can. */
enum abstract Size(Int) from Int {
	final Small = 1;
	final Large = 2;
}

/**
	Functions that end in a complete `switch` without a default in other ways
	than `return switch`. All give what they give without ReturnSwitchMacros,
	also for a size that is no constant.
 */
final class Endings {
	static function statement(size:Size):Int {
		switch size {
			case Small:
				return 1;
			case Large:
				return 2;
		}
	}

	static function lastElse(size:Size, first:Bool):String {
		if (first) {
			return "first";
		} else {
			return switch size {
				case Small: "small";
				case Large: "large";
			}
		}
	}

	static function insideTry(size:Size):String {
		try {
			return switch size {
				case Small: "small";
				case Large: throw new haxe.Exception("large");
			}
		} catch (error:haxe.Exception) {
			switch size {
				case Small:
					return "never";
				case Large:
					return error.message + "!";
			}
		}
	}

	static function nested(size:Size, other:Size):Null<String> {
		switch size {
			case Small:
				switch other {
					case Small:
						return "small small";
					case Large:
						return "small large";
				}
			case Large if (other == Small):
				return "large small";
			case Large:
				throw new haxe.Exception("too large");
		}
	}

	/** Names that ReturnSwitchMacros uses or once used, in the author's own code. */
	static function named(wphxHasCase:Bool, wphxReturned:Int, std:String, size:Size):String {
		switch size {
			case Small:
				return wordpresshx + wphxHasCase + wphxReturned + std;
			case Large:
				return "large";
		}
	}

	static final wordpresshx = "own ";

	/** `DefinedOnce` stops when Haxe reads this result type twice, which only a function with such a `switch` may need. */
	static function defined():Null<DefinedOnce<Int>> {
		return null;
	}

	static inline final SAVE = "save";
	static inline final DROP = "drop";

	/** Without a declared result type a function stays as it is. This result is `Void`, so a text that no case has is no error. */
	static function handled(action:String) {
		switch action {
			case SAVE:
				return Sys.println("saved");
			case DROP:
				return Sys.println("dropped");
		}
	}

	/** An added `return` would stop the `inline` at its call. */
	static function undeclared(size:Size)
		return switch size {
			case Small: "small";
			case Large: "large";
		}

	/** Haxe inlines this only with one `return` at its end. */
	static inline function inlined(size:Size):String {
		return switch size {
			case Small: "small";
			case Large: "large";
		}
	}

	/** A function whose result is `Void` stays as it is. */
	static function nothing(size:Size):Void {
		switch size {
			case Small:
				return;
			case Large:
				return;
		}
	}

	static function shown<T>(value:Null<T>):String {
		return value == null ? "null" : Std.string(value);
	}

	static function main():Void {
		for (size in ([Small, Large, 7] : Array<Size>)) {
			Sys.println([
				shown(statement(size)),
				shown(lastElse(size, true)),
				shown(lastElse(size, false)),
				shown(insideTry(size)),
				shown(inline undeclared(size)),
				shown(inlined(size))
			].join(" "));
			Sys.println(shown(named(false, 3, "!", size)) + " " + shown(defined()));
			for (other in ([Small, Large, 7] : Array<Size>)) {
				Sys.println(try shown(nested(size, other)) catch (error:haxe.Exception) error.message);
			}
			nothing(size);
		}
		handled("drop");
		handled("other");
	}
}
