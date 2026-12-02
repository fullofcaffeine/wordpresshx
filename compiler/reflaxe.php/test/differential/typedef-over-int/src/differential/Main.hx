package differential;

/**
	Values typed through a typedef of Int.

	`typedef Count = Int` gives Int a second name, so every operation on a Count
	is an Int operation, including 32-bit wraparound, truncating division, and
	remainder. reflaxe.php used to compare printed type names and rejected
	`Count` because it does not print as "Int".
**/
typedef Count = Int;

/** A typedef of a typedef is followed all the way to Int. **/
typedef Tally = Count;

/** Typedefs of other admitted types are followed the same way. **/
typedef Label = String;

class Main {
	static function add(left:Count, right:Count):Count {
		return left + right;
	}

	static function next(value:Tally):Tally {
		return value + 1;
	}

	static function isNonZero(value:Count):Bool {
		return value != 0;
	}

	static function describe(name:Label):Label {
		return "count " + name;
	}

	public static function main():Void {
		final sum:Count = add(40, 2);
		if (sum == 42) {
			Sys.println("add(40, 2) == 42");
		} else {
			Sys.println("add(40, 2) != 42");
		}

		var counter:Tally = 0;
		while (counter < 3) {
			counter = next(counter);
		}
		if (counter == 3) {
			Sys.println("counted to 3");
		} else {
			Sys.println("did not count to 3");
		}

		final wrapped:Count = add(2147483647, 1);
		if (wrapped == -2147483647 - 1) {
			Sys.println("add(2147483647, 1) wraps to -2147483648");
		} else {
			Sys.println("add(2147483647, 1) does not wrap");
		}

		final values:Array<Count> = [7, 8, 9];
		if (values[2] == 9) {
			Sys.println("values[2] == 9");
		} else {
			Sys.println("values[2] != 9");
		}

		final quotient:Count = Std.int(sum / 4);
		final remainder:Count = sum % 5;
		final negated:Count = -sum;
		if (quotient == 10) {
			Sys.println("Std.int(42 / 4) == 10");
		} else {
			Sys.println("Std.int(42 / 4) != 10");
		}
		if (isNonZero(remainder)) {
			Sys.println("42 % 5 is not zero");
		} else {
			Sys.println("42 % 5 is zero");
		}
		if (negated == -42) {
			Sys.println("-42 == -42");
		} else {
			Sys.println("-42 != -42");
		}

		Sys.println(describe("done"));
	}
}
