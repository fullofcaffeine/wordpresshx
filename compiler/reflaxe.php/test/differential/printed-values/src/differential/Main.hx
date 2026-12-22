package differential;

typedef Order = {
	final title:String;
	final count:Int;
}

/**
	`+` adds two Ints and joins texts, and the type of the expression says
	which. Sys.println takes a value of any type, so its argument may be either.

	The value in each comment was worked out by hand from the Haxe language
	rules, not copied from a run.
**/
class Main {
	public static function main():Void {
		Printed.sums(2, "a");
		Printed.numbers(2, {title: "Soup", count: 5});
		Printed.wrapped(2147483647);
		Printed.chosen(true, 2);
		Printed.counted(3);
		Joined.grouped(2, "a");
		Joined.passed(2, "a", {title: "x" + (1 + 2), count: 1 + Printed.same(2)});
		Joined.compared(2, "a");
	}
}

/** An Int as the printed value. **/
class Printed {
	public static function same(value:Int):Int {
		return value;
	}

	public static function sums(count:Int, text:String):Void {
		Sys.println(1 + same(2)); // 3
		Sys.println((1 + same(2))); // 3
		Sys.println(1 + 2); // 3
		Sys.println(-5 + same(2)); // -3
		Sys.println(same(1) * 2 + 3); // 5
		Sys.println(count + count + count); // 6
		Sys.println(text.length + count); // 3
		Sys.println((text + count).length + 1); // 3
		Sys.println(Std.int(same(7) / 2) + 1); // 4
	}

	public static function numbers(count:Int, order:Order):Void {
		final sizes = [4, 5];
		Sys.println(7); // 7
		Sys.println(count); // 2
		Sys.println(-count); // -2
		Sys.println(same(3)); // 3
		Sys.println(same(1) - count); // -1
		Sys.println(same(7) % 4); // 3
		Sys.println(order.count); // 5
		Sys.println(order.count + 1); // 6
		Sys.println(sizes[0] + sizes[1]); // 9
		Sys.println(sizes.length); // 2
	}

	/** A result past 32 bits starts again at the other end of the range. **/
	public static function wrapped(largest:Int):Void {
		Sys.println(largest + 1); // -2147483648
		Sys.println(0x7fffffff + 1); // -2147483648
		Sys.println(largest + largest); // -2
		Sys.println(largest * 3); // 2147483645
		Sys.println(0 - largest - 2); // 2147483647
	}

	public static function chosen(ready:Bool, size:Int):Void {
		Sys.println(ready ? 1 + same(2) : 9); // 3
		Sys.println(!ready ? 1 : size + size); // 4
		Sys.println(switch (size) {
			case 2: 1 + same(2);
			case _: 0;
		}); // 3
		Sys.println(ready ? "yes" : "no"); // yes
	}

	public static function counted(count:Int):Void {
		Sys.println(count++ + 1); // 4
		Sys.println(count--); // 4
		Sys.println(--count); // 2
		for (index in 0...2) {
			Sys.println(index + count); // 2, 3
		}
		for (size in [3, 4]) {
			Sys.println(size + 1); // 4, 5
		}
	}
}

/** Sums and texts in one expression, and in the other places that take text. **/
class Joined {
	public static function grouped(count:Int, text:String):Void {
		Sys.println(1 + Printed.same(2) + text); // 3a
		Sys.println(text + 1 + 2); // a12
		Sys.println(text + (1 + 2)); // a3
		Sys.println(text + 1 + Printed.same(2)); // a12
		Sys.println(text + (1 + Printed.same(2))); // a3
		Sys.println(count + (count + text)); // 22a
		Sys.println(count + count + text + count + count); // 4a22
		Sys.println('$count${count + 1}'); // 23
		Sys.println("" + (count + 1)); // 3
		Sys.println(Std.string(count + 1)); // 3
		Sys.println(text + (count - 5) + -3); // a-3-3
		Sys.println(text + (count == 2 ? 1 + count : 0)); // a3
		Sys.println([text + (count + 1), "" + count + 1].join("-")); // a3-21
	}

	public static function passed(count:Int, text:String, order:Order):Void {
		Sys.println(label(1 + count, text + (1 + count))); // a3:3
		Sys.println(order.title + order.count); // x33
		final total = 1 + count;
		Sys.println(total + text); // 3a
		var line = text;
		line += 1 + count;
		line += count;
		Sys.println(line); // a32
	}

	static function label(count:Int, text:String):String {
		return text + ":" + count;
	}

	public static function compared(count:Int, text:String):Void {
		Sys.println(1 + count == 3 ? "same" : "other"); // same
		Sys.println("" + (1 + count) == "12" ? "same" : "other"); // other
		Sys.println(9 + count < 12 ? "less" : "more"); // less
		switch (text + (1 + count)) {
			case "a3":
				Sys.println("sum"); // sum
			case _:
				Sys.println("other");
		}
	}
}
