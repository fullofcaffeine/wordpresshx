package differential;

typedef Progress = {
	final done:Int;
	final total:Int;
}

/** Numbers read from text, divided by numbers known only at run time, and as bits. **/
final class Numbers {
	public static function show():Void {
		for (text in [
			"12",
			" 12",
			"12abc",
			"",
			"abc",
			"-5",
			"+5",
			"- 5",
			"1e3",
			"1.9",
			"2147483647",
			"2147483648",
			"-2147483648",
			"-2147483649",
			"4294967296",
			"99999999999999999999",
			"000000000000000000012",
			"\t\n\r\x0b\x0c12",
			"\u00a012",
			"--5",
			"007",
			"0b11",
			"1_000",
			"٣",
			"-",
			" ",
			"-0",
			"00x10",
			"é5"
		]) {
			Steps.print('parse "$text" ' + (Std.parseInt(text) ?? -99) + " " + ((Std.parseInt(text) ?? 1) + 1));
		}
		// PHP's linters refuse a text in the code such as 0x1F.
		for (digits in [
			"",
			"1F",
			"1fz",
			"ZZ",
			" ff",
			"7FFFFFFF",
			"FFFFFFFF",
			"80000000",
			"100000000",
			"00000000001"
		]) {
			for (sign in ["", "-", "+", " \t-", "- "]) {
				Steps.print('parse "$sign" "$digits" '
					+ (Std.parseInt(sign + "0x" + digits) ?? -99)
					+ " "
					+ (Std.parseInt(sign + "0X" + digits) ?? -99));
			}
		}
		Steps.print("after a character 0 " + (Std.parseInt("\x0012") ?? -99));
		final numbers = [0, 1, -1, 2, -2, 3, 5, -5, 7, 60, -60, 2147483647, -2147483648];
		for (first in numbers) {
			for (second in numbers) {
				Steps.print(first + " " + second + " " + divided(first, second) + " " + rounded(first, second) + " " + Std.int(Math.max(first, second))
					+ " " + Std.int(Math.min(first, second)) + " " + bits(first, second));
			}
			Steps.print(first + " by a constant " + Math.floor(first / 7) + " " + Math.ceil(first / 7) + " " + Math.round(first / 2) + " "
				+ Math.round(first / -2) + " " + Std.int(first / -7));
			for (distance in [0, 1, 5, 31, 32, 33, -1, 64]) {
				Steps.print("  by " + distance + " " + (first << distance) + " " + (first >> distance) + " " + (first >>> distance));
			}
		}
		Steps.print("written "
			+ (1 << 4)
			+ " "
			+ (1 << 31)
			+ " "
			+ (-1 >>> 28)
			+ " "
			+ (-9 >> 1)
			+ " "
			+ ~7
			+ " "
			+ (6 & 3 | 8 ^ 1)
			+ " "
			+ (~1 & 0xFF));
		var flags = 1;
		flags |= 4;
		flags ^= 1;
		flags <<= 30;
		flags >>= 3;
		flags >>>= 1;
		flags &= -2;
		Steps.print("flags " + flags + ((flags & 4) != 0 ? " set" : " clear"));
		Steps.print(percent({done: 1, total: 3}) + " " + percent({done: 2, total: 0}) + " " + average([1, 2, 4]) + " " + average([]));
	}

	static function divided(first:Int, second:Int):String {
		if (second == 0) {
			return "none";
		}
		return Std.int(first / second) + " " + first % second;
	}

	static function rounded(first:Int, second:Int):String {
		// Haxe's interpreter gives 0 for Math.floor(-2147483648.0), although that number is an Int. PHP gives the number.
		if (first == -2147483648 && second == 1) {
			return "the smallest";
		}
		return second > 0 ? Math.floor(first / second) + " " + Math.ceil(first / second) + " " + Math.round(first / second) : "none";
	}

	static function bits(first:Int, second:Int):String {
		return (first & second) + " " + (first | second) + " " + (first ^ second) + " " + ~first;
	}

	static function percent(progress:Progress):Int {
		return progress.total != 0 ? Std.int(progress.done * 100 / progress.total) : 0;
	}

	static function average(numbers:Array<Int>):Int {
		var sum = 0;
		for (number in numbers) {
			sum += number;
		}
		return numbers.length == 0 ? 0 : Math.round(sum / numbers.length);
	}
}
