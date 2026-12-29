package differential;

/**
	Values typed through a plain abstract over Int.

	`Score` declares no fields: no methods, operator overloads, or conversion
	functions. A Score is therefore an Int at run time, and `from Int to Int`
	only lets the typer accept an Int where a Score is expected and the other
	way round, without adding code. Arithmetic on a Score is Int arithmetic,
	including 32-bit wraparound. (Haxe itself rejects `Score + Score` and
	`Score < Int` for an abstract without operators, so the program converts
	to Int for those.)
**/
abstract Score(Int) from Int to Int {}

/** The same rule applies to a plain abstract over another admitted type. **/
abstract Name(String) from String to String {}

/** A generic plain abstract is followed with its type argument applied. **/
abstract Boxed<T>(T) from T to T {}

/** A record can use a plain abstract for each of its three scalar field types. **/
typedef Result = {
	final name:Name;
	final score:Score;
	final visible:Boxed<Bool>;
}

class Main {
	static function describe(result:Result):String {
		return result.visible ? result.name + " " + Std.string(result.score) : "hidden";
	}

	static function raise(score:Score):Score {
		final raised:Score = score + 10;
		return raised;
	}

	static function total(first:Score, second:Score):Int {
		final firstValue:Int = first;
		final secondValue:Int = second;
		return firstValue + secondValue;
	}

	static function differs(first:Score, second:Score):Bool {
		return first != second;
	}

	static function greet(name:Name):Name {
		return "hello " + name;
	}

	static function unboxNext(value:Boxed<Int>):Int {
		final plainValue:Int = value;
		return plainValue + 1;
	}

	public static function main():Void {
		final start:Score = 5;
		final name:Name = "First";
		final visible:Boxed<Bool> = true;
		Sys.println(describe({name: name, score: start, visible: visible}));

		final raised = raise(start);
		if (raised == 15) {
			Sys.println("raise(5) == 15");
		} else {
			Sys.println("raise(5) != 15");
		}

		if (differs(start, raised)) {
			Sys.println("5 and 15 differ");
		} else {
			Sys.println("5 and 15 are equal");
		}

		if (total(raised, 2147483647) == -2147483647 + 13) {
			Sys.println("total(15, 2147483647) wraps to -2147483634");
		} else {
			Sys.println("total(15, 2147483647) does not wrap");
		}

		var climbing:Score = 0;
		var steps = 0;
		while (steps < 3) {
			climbing = climbing + 1;
			steps = steps + 1;
		}
		final plain:Int = climbing;
		if (plain == 3) {
			Sys.println("climbed to 3");
		} else {
			Sys.println("did not climb to 3");
		}

		Sys.println(greet("abstract"));

		if (unboxNext(2147483647) == -2147483647 - 1) {
			Sys.println("unboxNext(2147483647) wraps to -2147483648");
		} else {
			Sys.println("unboxNext(2147483647) does not wrap");
		}
	}
}
