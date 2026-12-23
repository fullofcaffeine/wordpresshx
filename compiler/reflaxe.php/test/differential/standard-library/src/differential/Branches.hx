package differential;

/** Function literals that leave through an `if` with an `else if`, and code after it, in each order. **/
final class Branches {
	public static function show():Void {
		final numbers = [3, -1, 2147483647, 0, 3, -2147483648, 12, -7];

		final up = numbers.copy();
		up.sort((a, b) -> {
			if (a > b)
				return 1;
			else if (a < b)
				return -1;
			return 0;
		});
		final down = numbers.copy();
		down.sort((a, b) -> {
			if (a == b) {} else if (a > b) {
				return -1;
			} else {
				return 1;
			}
			return 0;
		});
		final nested = ["b", "", "ab", "a", "ba", "b"];
		nested.sort((a, b) -> {
			if (a.length == b.length) {
				if (a < b) {
					return -1;
				} else if (a > b) {
					return 1;
				}
			} else {
				return a.length - b.length;
			}
			return 0;
		});
		Steps.print(shown(up) + "|" + shown(down) + "|" + nested.join(","));

		Steps.print(numbers.map(number -> {
			if (number > 5)
				return "more";
			else if (number < 0)
				return "less";
			return "" + number;
		}).join(" "));
		Steps.print(numbers.map(number -> {
			if (number > 5) {
				return "more";
			} else if (number < 0) {
				if (number == -7) {
					return "seven";
				}
			} else {
				return "some";
			}
			if (number == -1) {
				return "one";
			}
			return "less";
		}).join(" "));
		Steps.print(shown(numbers.filter(number -> {
			if (number == 3)
				return false;
			else if (number > 0)
				return true;
			return number == 0;
		})));

		// Haxe works these out when it inlines map and filter.
		Steps.print(shown(numbers.map(number -> number > 0 ? Math.round(-1 / 2) : Math.round(1 / 2)))
			+ " "
			+ shown(numbers.map(_ -> Math.round(-3 / 2) - Math.round(7 / 3)))
			+ " "
			+ shown(numbers.map(_ -> Math.floor(-7 / 2) + Math.ceil(-7 / 2) * Math.round(-7 / 2)))
			+ " "
			+ shown(numbers.filter(number -> number > Math.round(5 / 2))));
	}

	static function shown(numbers:Array<Int>):String {
		return numbers.map(number -> number + "").join(" ");
	}
}
