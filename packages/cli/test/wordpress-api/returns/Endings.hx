package;

/** `from Int` lets the test give a number that is no constant, as an extern can. */
enum abstract Size(Int) from Int {
	final Small = 1;
	final Large = 2;
}

/**
	Functions that end in a complete `switch` without a default in other ways
	than `return switch`. ReturnSwitchMacros adds a `return` to each but
	`inlined`, `nothing`, `defined` and `numbered`, and all give what they give without it, also for a
	size that is no constant.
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

	static function undeclared(size:Size) {
		return switch size {
			case Small: "small";
			case Large: "large";
		}
	}

	static function arrow(size:Size)
		return switch size {
			case Small: 1;
			case Large: 2;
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

	/** Haxe knows here only that the result may be null. */
	static function unknown(size:Size) {
		switch size {
			case Small:
				return null;
			case Large:
				throw new haxe.Exception("no value");
		}
	}

	/** Haxe learns the result type from the call, which may not become a nullable one. */
	static function either(size:Size, small, large) {
		switch size {
			case Small:
				return small;
			case Large:
				return large;
		}
	}

	/** The names that ReturnSwitchMacros uses, in the author's own code. */
	static function named(wphxHasCase:Bool, wphxReturned:Int, size:Size):String {
		switch size {
			case Small:
				return wordpresshx + wphxHasCase + wphxReturned;
			case Large:
				return "large";
		}
	}

	static final wordpresshx = "own ";

	/** `DefinedOnce` stops when Haxe reads this result type twice, which only a function with such a `switch` may need. */
	static function defined():Null<DefinedOnce<Int>> {
		return null;
	}

	/** A number that no case has is no error here, because the result is `Void`. */
	static function numbered(number:Int) {
		switch number {
			case 1:
				return Sys.println("one");
			case 2:
				return Sys.println("two");
		}
	}

	/** Its result is inferred as `Void`, so it can return no null. */
	static function printed(size:Size)
		return switch size {
			case Small: Sys.println("printed small");
			case Large: Sys.println("printed large");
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
				shown(undeclared(size)),
				shown(arrow(size)),
				try shown(unknown(size)) catch (error:haxe.Exception) error.message,
				shown(inlined(size))
			].join(" "));
			final chosen:String = either(size, "a", "b");
			Sys.println(shown(chosen) + " " + shown(named(false, 3, size)) + " " + shown(defined()));
			for (other in ([Small, Large, 7] : Array<Size>)) {
				Sys.println(try shown(nested(size, other)) catch (error:haxe.Exception) error.message);
			}
			printed(size);
			nothing(size);
		}
		numbered(2);
	}
}
