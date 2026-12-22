package;

/** The results of a write, as in `PostUpdate`. */
enum Answer {
	Stored(text:String);
	Refused;
	Failed;
}

typedef Nothing = Void;

/** Functions that end in a complete `return switch`, and ones that ReturnSwitchMacros must leave alone. */
final class Returns {
	static function text(answer:Answer):String {
		return switch answer {
			case Stored(text): text;
			case Refused: "refused";
			case Failed: "failed";
		};
	}

	static function chosen<T>(answer:Answer, first:T, second:T):T
		return switch answer {
			case Stored(_): first;
			case Refused | Failed: second;
		}

	static function typed(answer:Answer):Null<Int> {
		return (switch answer {
			case Stored(_): 1;
			case Refused | Failed: null;
		} : Null<Int>);
	}

	/** No variable can hold the value of these two. */
	static function alias(answer:Answer):Nothing
		return switch answer {
			case Stored(text): Sys.println(text);
			case Refused | Failed: Sys.println("nothing");
		}

	static function qualified(answer:Answer):StdTypes.Void
		return switch answer {
			case Stored(text): Sys.println(text);
			case Refused | Failed: Sys.println("nothing");
		}

	static function main():Void {
		for (answer in [Stored("stored"), Refused, Failed]) {
			Sys.println(text(answer) + " " + chosen(answer, 1, 2) + " " + typed(answer));
			alias(answer);
			qualified(answer);
		}
	}
}
