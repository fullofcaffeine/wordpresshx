package differential;

/**
	Operator trees whose PHP spelling needs parentheses.

	Haxe resolves precedence into the typed tree. PHP reads the printed text with
	its own precedence, which differs: `!` binds tighter than `!==` and `<`, and
	`%` shares a level with `*` instead of binding tighter. Each line prints the
	answer Haxe computes; the PHP build must print the same.
**/
class Main {
	static function notStringNotEqual(a:String, b:String):Bool {
		return !(a != b);
	}

	static function notStringLess(a:String, b:String):Bool {
		return !(a < b);
	}

	static function notIntNotEqual(a:Int, b:Int):Bool {
		return !(a != b);
	}

	static function remainderInsideProduct(seed:Int):Int {
		return seed * 5 % 3;
	}

	static function constantRemainderInsideProduct(unused:Int):Int {
		return 4 * 5 % 3;
	}

	static function subtractGroupedDifference(a:Int, b:Int, c:Int):Int {
		return a - (b - c);
	}

	static function multiplyGroupedSum(a:Int, b:Int, c:Int):Int {
		return a * (b + c);
	}

	public static function main():Void {
		if (notStringNotEqual("a", "b")) {
			Sys.println("!(\"a\" != \"b\") = true");
		} else {
			Sys.println("!(\"a\" != \"b\") = false");
		}
		if (notStringLess("b", "a")) {
			Sys.println("!(\"b\" < \"a\") = true");
		} else {
			Sys.println("!(\"b\" < \"a\") = false");
		}
		if (notIntNotEqual(1, 2)) {
			Sys.println("!(1 != 2) = true");
		} else {
			Sys.println("!(1 != 2) = false");
		}
		if (remainderInsideProduct(4) == 8) {
			Sys.println("seed 4 * 5 % 3 == 8");
		} else {
			Sys.println("seed 4 * 5 % 3 != 8");
		}
		if (constantRemainderInsideProduct(0) == 8) {
			Sys.println("constant 4 * 5 % 3 == 8");
		} else {
			Sys.println("constant 4 * 5 % 3 != 8");
		}
		if (subtractGroupedDifference(10, 4, 3) == 9) {
			Sys.println("10 - (4 - 3) == 9");
		} else {
			Sys.println("10 - (4 - 3) != 9");
		}
		if (multiplyGroupedSum(2, 3, 4) == 14) {
			Sys.println("2 * (3 + 4) == 14");
		} else {
			Sys.println("2 * (3 + 4) != 14");
		}
	}
}
