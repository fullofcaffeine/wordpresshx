package;

import Endings.Size;
import haxe.Exception;

/**
	Functions whose last `return` has a value that ends in a complete `switch`
	without a default. `seen` writes down each part that runs, so that a part
	that runs twice, or in another order, changes the output.
**/
final class Values {
	static final parts:Array<String> = [];

	static function seen<T>(part:String, value:T):T {
		parts.push(part);
		return value;
	}

	static function ternary(size:Size, name:Null<String>):{text:String} {
		return seen("name", name) == null ? {text: seen("none", "none")} : switch seen("size", size) {
			case Small: {text: seen("small", "small")};
			case Large: {text: seen("large", "large")};
		}
	}

	static function firstBranch(size:Size, first:Bool):String
		return first ? switch size {
			case Small: seen("small", "small");
			case Large: seen("large", "large");
		} : seen("second", "second");

	static function bothBranches(size:Size, first:Bool):String {
		return if (seen("first", first)) switch size {
			case Small: "first small";
			case Large: "first large";
		} else {
			final word = seen("word", "second ");
			switch size {
				case Small: word + "small";
				case Large: word + "large";
			}
		}
	}

	static function ternaries(size:Size, first:Bool):String {
		return first ? "first" : size == Small ? "small" : switch size {
			case Small: "never";
			case Large: "large";
		}
	}

	static function inCase(size:Size, first:Bool):String {
		return switch first {
			case true:
				"first";
			case false:
				switch size {
					case Small: "small";
					case Large: "large";
				}
		}
	}

	static function inDefault(size:Size, number:Int):String {
		return switch number {
			case 1:
				"one";
			default:
				switch size {
					case Small: "small";
					case Large: "large";
				}
		}
	}

	static function inTry(size:Size):String {
		return try switch size {
			case Small: seen("small", "small");
			case Large: throw new Exception("large");
		} catch (error:Exception)
			switch size {
				case Small: "never";
				case Large: seen("caught", error.message + "!");
			}
	}

	static function marked(size:Size, first:Bool):String {
		return @:marked ((first ? "first" : (switch size {
			case Small: "small";
			case Large: "large";
		})) : String);
	}

	/** The null safety of Haxe takes a `??` before a `switch` over constants for a value that can be null, so the result is one. */
	static function otherwise(size:Size, name:Null<String>):Null<String> {
		return name ?? switch seen("size", size) {
			case Small: "small";
			case Large: "large";
		}
	}

	static function and(size:Size, first:Bool):Bool {
		return seen("first", first) && switch seen("size", size) {
			case Small: true;
			case Large: false;
		}}

	static function or(size:Size, first:Bool):Bool {
		return seen("first", first) || switch seen("size", size) {
			case Small: true;
			case Large: false;
		}}

	static inline function inlined(size:Size, first:Bool):String {
		return first ? "first" : switch size {
			case Small: "small";
			case Large: "large";
		}
	}

	/** Statements, each with a `return`. */
	static function statement(size:Size, first:Bool):String {
		first ? return "first" : switch size {
			case Small:
				return seen("small", "small");
			case Large:
				return size == Small ? "never" : switch size {
					case Small: "never";
					case Large: seen("large", "large");
				}
		};
	}

	/** Haxe gives a macro an empty `default` in a form of its own. */
	static function emptyDefault(size:Size, number:Int):Void {
		switch number {
			case 1:
				seen("one", 1);
			default:
		}
	}

	static function line(name:String, value:Null<String>):Void {
		Sys.println('$name: ${value == null ? "null" : value} (${parts.join(", ")})');
		parts.resize(0);
	}

	static function main():Void {
		for (size in ([Small, Large] : Array<Size>)) {
			line("ternary", ternary(size, null).text);
			line("ternary", ternary(size, "name").text);
			line("otherwise", otherwise(size, null));
			line("otherwise", otherwise(size, "name"));
			line("inDefault", inDefault(size, 1));
			line("inDefault", inDefault(size, 2));
			line("inTry", inTry(size));
			emptyDefault(size, 1);
			line("emptyDefault", null);
			for (first in [true, false]) {
				line("firstBranch", firstBranch(size, first));
				line("bothBranches", bothBranches(size, first));
				line("ternaries", ternaries(size, first));
				line("inCase", inCase(size, first));
				line("marked", marked(size, first));
				line("and", and(size, first) ? "true" : "false");
				line("or", or(size, first) ? "true" : "false");
				line("inlined", inlined(size, first));
				line("statement", statement(size, first));
			}
		}
		// A size that no case has, which only PHP code or an extern can give.
		final unknown:Size = 7;
		line("unknown", firstBranch(unknown, true));
		line("unknown", otherwise(unknown, null));
	}
}
