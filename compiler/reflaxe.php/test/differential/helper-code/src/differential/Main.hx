package differential;

/**
	Ordinary helper code whose PHP once broke strict PHP coding standards, so
	that a build which checks them refused it: calls of a class's own methods,
	comparisons with a constant, `else if`, literal text next to literal text,
	an array read by a constant index, and a list of strings as a parameter.
	`expected` holds the PHP, reviewed by hand.
**/
final class Main {
	public static function main():Void {
		Sys.println(Helpers.sum(1, 2));
		Sys.println(Helpers.sum(2147483647, 1));
		Sys.println(Helpers.sum(-2147483648, -1));
		Sys.println(Helpers.sizes(0));
		Sys.println(Helpers.sizes(1));
		Sys.println(Helpers.sizes(7));
		Sys.println(Helpers.sizes(8));
		Sys.println(Helpers.sizes(-3));
		Sys.println(Helpers.sizes(40));
		Sys.println(Helpers.kind("a"));
		Sys.println(Helpers.kind("b"));
		Sys.println(Helpers.kind(""));
		Sys.println(Helpers.kind("abc"));
		Sys.println(Helpers.same(6));
		Sys.println(Helpers.same(0));
		Sys.println(Helpers.quoted("x"));
		Sys.println(Helpers.listed(["one", "two"], "three"));
		Sys.println(Helpers.ends(4, 9));
		Sys.println(Helpers.counted(4));
		Sys.println(Helpers.counted(0));
		Sys.println(Helpers.sized(true, "b"));
		Sys.println(Helpers.sized(false, "a"));
		Sys.println(Helpers.dashed(["one", "two"]));
	}
}

final class Helpers {
	/** A call of the class's own method, which the first report of this problem had. */
	public static function sum(left:Int, right:Int):String {
		return Std.string(plus(left, right));
	}

	static function plus(left:Int, right:Int):Int {
		return left + right;
	}

	static function twice(value:Int):Int {
		return value * 2;
	}

	/** `else if`, and an if as the only code of an else block, are one chain in PHP. */
	public static function sizes(count:Int):String {
		if (count == 0) {
			return "none";
		} else if (count % 7 == 0) {
			return "weeks";
		} else if (count < 0) {
			return "negative " + Std.string(-count);
		} else {
			if (count != 1 && isLarge(count)) {
				return "large";
			} else {
				return "small";
			}
		}
	}

	static function isLarge(count:Int):Bool {
		if (count > 30) {
			return true;
		} else {
			return false;
		}
	}

	/** Haxe types a switch with one case as this comparison with its constant. */
	public static function kind(name:String):String {
		return switch (name) {
			case "a": "first";
			case _: name == "" ? "empty" : name != "b" ? "other " + name : "second";
		}
	}

	/** A local, a computed value and a call on the left of a call. */
	public static function same(count:Int):String {
		final whole = count == twice(count) ? "same" : "different";
		final rest = count % 4 == twice(1) ? "two left" : "not two left";
		final calls = twice(count) == plus(count, count) ? "equal" : "unequal";
		return whole + ", " + rest + ", " + calls;
	}

	public static function quoted(text:String):String {
		return "<" + "p>" + text + "</" + "p>" + ("\n" + "end");
	}

	public static function listed(names:Array<String>, last:String):String {
		return names.join(", ") + " and " + last;
	}

	public static function ends(first:Int, last:Int):String {
		return Std.string(outer(first, last));
	}

	static function outer(first:Int, last:Int):Int {
		final bounds = [first, last];
		bounds.push(plus(first, last));
		bounds[0] = bounds[2];
		return bounds[0] * 100 + bounds[1];
	}

	/** What the refusals of `+=`, `++` and `for` tell an author to write. */
	public static function counted(limit:Int):String {
		return Std.string(total(limit));
	}

	/** What the refusal of a conditional Int tells an author to write, with a Bool and a String condition. */
	public static function sized(wide:Bool, name:String):String {
		var size = 0;
		if (wide) {
			size = 2;
		} else {
			size = 1;
		}
		var rank = 0;
		if (name == "a") {
			rank = 10;
		} else {
			rank = 20;
		}
		return Std.string(size + rank);
	}

	/** What the refusal of a `for` loop tells an author to write for a list. */
	public static function dashed(names:Array<String>):String {
		return [for (name in names) "- " + name].join(", ");
	}

	static function total(limit:Int):Int {
		var index = 0;
		var sum = 0;
		while (index < limit) {
			sum = sum + index;
			index = index + 1;
		}
		return sum;
	}
}
