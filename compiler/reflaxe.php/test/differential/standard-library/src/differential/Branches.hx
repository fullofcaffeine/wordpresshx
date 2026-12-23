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
			+ shown(numbers.filter(number -> number > Math.round(5 / 2)))
			+ " "
			+ shown(numbers.map(_ -> Math.round(2147483647 / 1))));
		written();
	}

	/** Each way to write a number, which the compiler reads as text when it rounds. **/
	static function written():Void {
		Steps.print(Math.round(1_000.5) + " " + Math.floor(-1_234.5) + " " + Math.ceil(12e0_1) + " " + Math.round(-0.5) + " " + Math.round(.5) + " "
			+ Math.round(-.75) + " " + Math.floor(12.5e1) + " " + Math.ceil(1.25e+2) + " " + Math.round(125E-1) + " " + Math.round(1.5f64) + " "
			+ Math.floor(1_0.7_5f64));
		Steps.print(1_000 + " " + 0xFF_FF + " " + 0x7FFFFFFF + " " + 0xFFFFFFFF + " " + 5i32 + " " + 1_0i32 + " " + -1_0);
		Steps.print([1].map(_ -> Math.round(1_001 / 2) + " " + Math.round(0x11 / 2) + " " + Math.round(4 / 2) + " " + Math.floor(1_000.5) + " "
			+ Math.round(1_000.5) + " " + Math.round(1 / 3000000))
			.join(" "));
	}

	static function shown(numbers:Array<Int>):String {
		return numbers.map(number -> number + "").join(" ");
	}
}
