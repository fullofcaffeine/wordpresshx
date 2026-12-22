package differential;

/**
	The statements and values that ordinary helper code is made of: `++` and
	`+=`, an `if` without `else`, comparisons kept as a Bool, a conditional
	Int, an Int joined to text, `for` over a range, `switch`, and default
	arguments. `Steps.say` prints when it runs, so the output also shows the
	order in which each side is evaluated, and how often. `expected` holds the PHP
	of the counting, loop, switch and default classes, reviewed by hand, and
	bootstrap.php, which loads the 32-bit helper before each class that uses it,
	also one that uses it only for `++` or `+=`.
**/
final class Main {
	public static function main():Void {
		Sys.println("up " + Counting.up(4) + ", " + Counting.up(2147483647));
		Sys.println("down " + Counting.down(4) + ", " + Counting.down(-2147483648));
		Sys.println("postfix " + Counting.postfix(7) + ", " + Counting.postfix(2147483647));
		Sys.println("prefix " + Counting.prefix(7) + ", " + Counting.prefix(2147483647));
		Sys.println("returned " + Counting.returnedPostfix(5) + ", " + Counting.returnedPrefix(5));
		Sys.println("returned down " + Counting.returnedPostfixDown(-2147483648) + ", " + Counting.returnedPrefixDown(-2147483648));
		Sys.println("in a condition " + Counting.inCondition(3) + ", " + Counting.inCondition(4));
		Sys.println("in an argument " + Counting.inArgument(9));
		Sys.println("in text " + Counting.inText(1));
		Sys.println("added " + Counting.added(2147483647, 1) + ", " + Counting.added(1, 2));
		Sys.println("subtracted " + Counting.subtracted(-2147483648, 1) + ", " + Counting.subtracted(10, 3));
		Sys.println("multiplied " + Counting.multiplied(65536, 65536) + ", " + Counting.multiplied(2147483647, 2147483647));
		Sys.println("remainder " + Counting.remainder(17) + ", " + Counting.remainder(-17));
		Sys.println("own value " + Counting.ownValue(1073741824) + ", " + Counting.ownValue(3));
		Sys.println("with a call " + Counting.withCall(2));
		Sys.println("list " + Counting.listItem(5));

		Sys.println(Choosing.early(-1) + Choosing.early(0) + Choosing.early(12) + Choosing.early(3));
		Sys.println("clamped " + Choosing.clamped(-3) + ", " + Choosing.clamped(5) + ", " + Choosing.clamped(99));
		Sys.println("larger " + Choosing.larger(2, 3) + ", " + Choosing.larger(3, 2));
		Sys.println("raised " + Choosing.raisedToTen(9) + ", " + Choosing.raisedToTen(10) + ", " + Choosing.raisedToTwo(9));
		Sys.println("lazy " + Choosing.lazy(1) + ", " + Choosing.lazy(2));
		Sys.println("nested " + Choosing.nested(true, 4) + ", " + Choosing.nested(false, 4) + ", " + Choosing.nested(false, 40));
		Sys.println("branches " + Choosing.branches(1) + ", " + Choosing.branches(2) + ", " + Choosing.branches(7));
		Sys.println("sum " + Choosing.sum(true, 2147483647) + ", " + Choosing.sum(false, 2147483647));

		Sys.println(Comparing.all(1, 2) + " " + Comparing.all(2, 2) + " " + Comparing.all(3, 2));
		Sys.println(Comparing.words("a", "b") + " " + Comparing.words("b", "b") + " " + Comparing.words("1e1", "10"));
		Sys.println(Comparing.stored(5, "x") + " " + Comparing.stored(5, "") + " " + Comparing.stored(50, "x"));
		Sys.println(Comparing.order(1) + " " + Comparing.order(2) + " " + Comparing.order(3));
		Sys.println(Comparing.same(1, 2) + " " + Comparing.same(2, 1) + " " + Comparing.same(-1, 0));
		Sys.println(Comparing.changed(3) + " " + Comparing.changed(0));

		Sys.println(Text.page(2, 10));
		Sys.println(Text.page(-2147483648, 0));
		Sys.println(Text.sums(1, 2));
		Sys.println(Text.built(3));
		Sys.println(Text.replaced("a"));
		Sys.println(Text.onlyNumbers(4, 2));

		Sys.println("total " + Looping.total(5) + ", " + Looping.total(0) + ", " + Looping.total(-5));
		Sys.println("shrinking " + Looping.shrinking(6));
		Sys.println("bounds " + Looping.bounds(1, 3));
		Sys.println("last " + Looping.last(2147483645));
		Sys.println("table " + Looping.table(2, 3));
		Sys.println("skipped " + Looping.skipped(10));
		Sys.println("twice " + Looping.twice(3));
		Sys.println("constant " + Looping.constant("-"));
		Sys.println("until " + Looping.until(3, true) + ", " + Looping.until(3, false));
		Sys.println("names " + Looping.names(["x", "y", "z"]));
		Sys.println("literal " + Looping.literal("c"));

		Sys.println(Switching.size(0) + Switching.size(1) + Switching.size(2) + Switching.size(-7) + Switching.size(100));
		Sys.println(Switching.kind("1e1") + Switching.kind("10") + Switching.kind("post") + Switching.kind("page") + Switching.kind(""));
		Sys.println("assigned " + Switching.assigned(1) + ", " + Switching.assigned(2) + ", " + Switching.assigned(3));
		Sys.println("called " + Switching.called(0) + ", " + Switching.called(1) + ", " + Switching.called(5));
		Sys.println("guarded "
			+ Switching.guarded(0, true)
			+ Switching.guarded(0, false)
			+ Switching.guarded(9, false)
			+ Switching.guarded(1, false));
		Sys.println("statement " + Switching.statement(1) + ", " + Switching.statement(2) + ", " + Switching.statement(3));
		Sys.println("in a loop " + Switching.inLoop(8));
		Sys.println(Switching.inText(1) + Switching.inText(2) + Switching.inText(3));
		Sys.println("pair "
			+ Switching.pair(0, "a")
			+ Switching.pair(0, "b")
			+ Switching.pair(1, "a")
			+ Switching.pair(1, "b")
			+ Switching.pair(2, "a"));
		Sys.println("raised " + Switching.raised(0) + Switching.raised(1) + Switching.raised(2));
		Sys.println(States.list([{state: Draft, count: 2}, {state: Live, count: 1}, {state: Old, count: 0}]));
		Sys.println(States.label({state: Draft, count: 2}) + States.label({state: Live, count: 1}) + States.label({state: Old, count: 0}));
		Sys.println(States.marks({state: Draft, count: 2}));

		Sys.println(Defaults.label("Page"));
		Sys.println(Defaults.label("Page", 3));
		Sys.println(Defaults.label("Page", 3, false));
		Sys.println(Defaults.label("Page", 3, false, "!"));
		Sys.println(Defaults.label("Page", false));
		Sys.println(Defaults.label("Page", "?"));
		Sys.println(Defaults.label("Page", 4, false, null));
		Sys.println("steps " + Defaults.next(1) + ", " + Defaults.next(1, 5));
		Sys.println(Defaults.first("a") + " " + Defaults.first(2, "a"));
		Sys.println(Defaults.isLong(4) ? "long" : "short");
		Sys.println(Defaults.isLong(4, 3) ? "long" : "short");
	}
}

final class Steps {
	/** Prints that it ran, and gives its argument back. */
	public static function say(value:Int):Int {
		Sys.println("  step " + value);
		return value;
	}
}

final class Counting {
	public static function up(count:Int):Int {
		count++;
		++count;
		return count;
	}

	public static function down(count:Int):Int {
		count--;
		--count;
		return count;
	}

	/** The old value is kept and the local is one more. */
	public static function postfix(count:Int):String {
		final before = count++;
		return before + "/" + count;
	}

	public static function prefix(count:Int):String {
		final after = ++count;
		return after + "/" + count;
	}

	public static function returnedPostfix(count:Int):Int {
		return count++;
	}

	public static function returnedPrefix(count:Int):Int {
		return ++count;
	}

	public static function returnedPostfixDown(count:Int):Int {
		return count--;
	}

	public static function returnedPrefixDown(count:Int):Int {
		return --count;
	}

	public static function inCondition(count:Int):String {
		if (count++ > 3) {
			return "over " + count;
		}
		if (--count == 3) {
			return "three " + count;
		}
		return "other " + count;
	}

	public static function inArgument(count:Int):String {
		var result = 0;
		result = Steps.say(1) + Steps.say(count--) * Steps.say(2);
		return result + "/" + count;
	}

	public static function inText(count:Int):String {
		var text = "a" + count++ + "b";
		text += ++count;
		return text + "/" + count;
	}

	public static function added(total:Int, step:Int):Int {
		total += step;
		return total;
	}

	public static function subtracted(total:Int, step:Int):Int {
		total -= step - 0;
		return total;
	}

	public static function multiplied(total:Int, factor:Int):Int {
		total *= factor;
		return total;
	}

	public static function remainder(total:Int):Int {
		total %= 5;
		return total;
	}

	/** The right side is one value, computed before the change. */
	public static function ownValue(total:Int):Int {
		total += total + 1;
		total -= total - 3;
		total *= total - 1;
		return total;
	}

	public static function withCall(total:Int):Int {
		total += Steps.say(3) - Steps.say(4);
		total *= Steps.say(total);
		return total;
	}

	public static function listItem(first:Int):Int {
		final values = [first, 2147483647];
		values[0] += 10;
		values[0]--;
		values[1]++;
		return values[0] + values[1];
	}
}

final class Choosing {
	public static function early(count:Int):String {
		if (count < 0) {
			return "none;";
		}
		if (count == 0)
			return "zero;";
		var note = "";
		if (count > 10) {
			note = " (many)";
		} else if (count > 100) {
			note = " (never)";
		}
		return "some" + note + ";";
	}

	public static function clamped(count:Int):Int {
		if (count < 0) {
			count = 0;
		}
		if (count > 10) {
			count = 10;
		}
		return count;
	}

	/** Haxe copies the body of an inline method into both callers. */
	static inline function raised(count:Int, most:Int):Int {
		var next = count;
		if (next < most) {
			next++;
		}
		return next;
	}

	public static function raisedToTen(count:Int):Int {
		final result = raised(count, 10);
		return result;
	}

	public static function raisedToTwo(count:Int):Int {
		final result = raised(count, 2);
		return result;
	}

	public static function larger(left:Int, right:Int):Int {
		return left > right ? left : right;
	}

	/** Only the chosen side runs. */
	public static function lazy(count:Int):Int {
		return count == 1 ? Steps.say(10) : Steps.say(20);
	}

	public static function nested(wide:Bool, count:Int):String {
		final size = wide ? 1 : count > 10 ? 2 : 3;
		return "=" + ((wide ? 100 : 200) + size * (count > 10 ? -1 : 1));
	}

	/** A branch may hold other statements before its value. */
	public static function branches(count:Int):Int {
		final value = if (count == 1) {
			var inner = count;
			inner += 10;
			inner;
		} else if (count == 2) {
			20;
		} else {
			var inner = count * 2;
			inner++;
			inner;
		}
		return value;
	}

	public static function sum(wide:Bool, base:Int):String {
		return "=" + (base + (wide ? 1 : 0));
	}
}

final class Comparing {
	static function word(value:Bool):String {
		return value ? "y" : "n";
	}

	static function less(left:Int, right:Int):Bool {
		return left < right;
	}

	static function between(value:Int, low:Int, high:Int):Bool {
		return value >= low && value <= high || value == 100;
	}

	static function isLast(name:String, last:String):Bool {
		return name == last;
	}

	public static function all(left:Int, right:Int):String {
		return word(less(left, right)) + word(left <= right) + word(left > right) + word(left >= right) + word(left == right) + word(left != right)
			+ word(!(left < right)) + word(between(left, 2, right));
	}

	public static function words(left:String, right:String):String {
		return word(isLast(left, right)) + word(left != right) + word(left < right && right != "") + word(!(left == right));
	}

	public static function stored(count:Int, name:String):String {
		final few = count < 10;
		var named = name != "";
		final both = few && named;
		named = count > 20 || both;
		return word(few) + word(named) + word(both);
	}

	/** The right side of && and || runs only when it decides the result. */
	public static function order(count:Int):String {
		final both = Steps.say(count) > 1 && Steps.say(10) == 10;
		final either = Steps.say(count) > 2 || Steps.say(20) == 0;
		return word(both) + word(either);
	}

	/** Comparisons of comparisons, and a conditional Bool. */
	public static function same(left:Int, right:Int):String {
		final agree = (left < right) == (right > 0);
		final chosen = left > 0 ? right > 1 : left == -1;
		return word(agree) + word(chosen);
	}

	public static function changed(count:Int):String {
		final any = count-- > 0;
		return word(any) + count;
	}
}

final class Text {
	public static function page(page:Int, pages:Int):String {
		return "Page " + page + ' of $pages (${page - 1} before)' + "";
	}

	/** Int + Int is a sum until the first text. */
	public static function sums(left:Int, right:Int):String {
		return left + right + "|" + left + right + "|" + (left + right) + "|" +
			-left
			+ "|"
			+ -5
			+ 2147483647
			+ "|"
			+ left % 2 + "|" + left * right;
	}

	public static function built(count:Int):String {
		var text = "";
		text += "n=";
		text += count;
		text += count + 1;
		text += count > 2 ? " big" : " small";
		text += " " + count + 1;
		text += text;
		return text;
	}

	public static function replaced(text:String):String {
		var result = text;
		result = result + "b";
		if (result == "ab") {
			result = "<" + result + ">";
		}
		return result;
	}

	public static function onlyNumbers(left:Int, right:Int):String {
		return '$left$right' + Std.string(left > right ? left : 0);
	}
}

final class Looping {
	public static function total(count:Int):Int {
		var sum = 0;
		for (index in 0...count) {
			sum += index;
		}
		return sum;
	}

	/** The end is evaluated once, so the change in the body does not matter. */
	public static function shrinking(count:Int):String {
		var text = "";
		for (index in 0...count) {
			count -= 2;
			text += index;
		}
		return text + "/" + count;
	}

	public static function bounds(first:Int, last:Int):String {
		var text = "";
		for (index in Steps.say(first)...Steps.say(last) + 1) {
			text += Steps.say(index * 10) + ";";
		}
		for (index in first...last + 1) {
			text += index;
		}
		return text;
	}

	/** The last pass is next to the largest Int. */
	public static function last(first:Int):Int {
		var passes = 0;
		for (index in first...2147483647) {
			passes += index - first + 1;
		}
		return passes;
	}

	public static function table(rows:Int, columns:Int):String {
		var text = "";
		for (row in 0...rows) {
			for (column in 0...columns) {
				if (column > 0)
					text += ",";
				text += row * columns + column;
			}
			text += ";";
		}
		return text;
	}

	public static function skipped(count:Int):String {
		var text = "";
		for (index in 0...count) {
			if (index % 2 == 0) {
				continue;
			}
			if (index > 6) {
				break;
			}
			text += index;
		}
		return text;
	}

	/** Two loops, and two blocks, may use one name. */
	public static function twice(count:Int):String {
		var text = "";
		for (index in 0...count) {
			final next = index + 1;
			text += next;
		}
		for (index in 0...count) {
			final next = index * 2;
			text += next;
		}
		return text;
	}

	public static function constant(mark:String):String {
		var text = "";
		for (index in 0...3) {
			text += index;
		}
		for (_ in 0...2) {
			text += mark;
		}
		return text;
	}

	public static function until(limit:Int, stop:Bool):String {
		var count = 0;
		var done = false;
		while (!done && count < 10) {
			count++;
			if (count == limit && stop) {
				done = true;
			}
		}
		while (true) {
			if (count > 11) {
				break;
			}
			count += 5;
		}
		return "=" + count;
	}

	/** A loop over a list that is written in place, and a text the loop's body reads while it grows. */
	public static function literal(last:String):String {
		var text = "<";
		for (index in 0...2) {
			text += [for (name in ["a", "b", last]) text.length + name + index].join(" ") + ";";
		}
		return text;
	}

	public static function names(names:Array<String>):String {
		return [for (name in names) name == "y" ? name + 1 : name + 2].join(",");
	}
}

/** A record whose state is a closed enum abstract, so its cases need no default. */
typedef Entry = {
	final state:State;
	final count:Int;
}

enum abstract State(String) {
	final Draft = "draft";
	final Live = "live";
	final Old = "old";
}

final class States {
	public static function label(entry:Entry):String {
		return switch (entry.state) {
			case Draft: "Draft ";
			case Live: "Live ";
			case Old: "Old ";
		}
	}

	public static function list(entries:Array<Entry>):String {
		return [
			for (entry in entries)
				entry.count + " " + (switch (entry.state) {
					case Draft: "drafts";
					case Live: "live";
					case Old: "old";
				})
		].join(", ");
	}

	/** The end is a field of a record, which cannot change. */
	public static function marks(entry:Entry):String {
		var text = "";
		for (_ in 0...entry.count) {
			switch (entry.state) {
				case Draft:
					text += "d";
				case Live | Old:
					text += "x";
			}
		}
		return text;
	}
}

final class Switching {
	/** The subject changes the local that the cases read. */
	public static function raised(count:Int):String {
		switch (count++) {
			case 0:
				return "zero " + count + " ";
			case 1:
				count *= 10;
			default:
				count = switch (++count) {
					case 4: 40;
					case _: count;
				}
		}
		return "now " + count + " ";
	}

	public static function size(count:Int):String {
		return switch (count) {
			case 0: "none ";
			case 1 | 2: "few ";
			case -7: "odd ";
			case _: "many ";
		}
	}

	/** PHP's own switch would take "1e1" and "10" for one value. */
	public static function kind(name:String):String {
		switch (name) {
			case "10":
				return "ten ";
			case "post":
				return "Post ";
			case "page":
				return "Page ";
			case "":
				return "empty";
			default:
		}
		return "other ";
	}

	public static function assigned(count:Int):Int {
		var value = switch (count) {
			case 1: 10;
			case 2:
				final double = count * 2;
				double + 1;
			case _: 0;
		};
		value += switch (count) {
			case 1: 100;
			case 3: 300;
			case _: 0;
		};
		return value;
	}

	/** The subject is evaluated once. */
	public static function called(count:Int):String {
		return switch (Steps.say(count) + 1) {
			case 1: "one";
			case 2: "two";
			case other: "other " + other;
		}
	}

	public static function guarded(count:Int, open:Bool):String {
		return switch (count) {
			case 0 if (open): "open ";
			case 0: "closed ";
			case large if (large > 5): "large ";
			case _: "small ";
		}
	}

	public static function statement(count:Int):Int {
		var value = 0;
		switch (count) {
			case 1:
				value = 1;
				value++;
			case 2:
				value -= 1;
		}
		return value;
	}

	/** break leaves the loop, not the switch. */
	public static function inLoop(count:Int):String {
		var text = "";
		for (index in 0...count) {
			switch (index) {
				case 1:
					continue;
				case 4:
					break;
				case _:
					text += index;
			}
			text += ".";
		}
		return text;
	}

	public static function inText(count:Int):String {
		return "<" + (switch (count) {
			case 1: "one";
			case 2: "two";
			case _: "more";
		}) + ">";
	}

	/** Haxe copies the last case into the branches for 1 and for every other number. */
	public static function pair(count:Int, name:String):String {
		return switch [count, name] {
			case [0, "a"]: "both ";
			case [0, _]: "zero ";
			case [1, "a"]: "one ";
			case _:
				final rest = name + count;
				rest + " ";
		}
	}
}

final class Defaults {
	public static function label(text:String, page:Int = -1, brackets:Bool = true, end:String = "."):String {
		return (brackets ? "[" : "") + text + " " + page + (brackets ? "]" : "") + end;
	}

	public static function next(count:Int, step:Int = 1):Int {
		return count + step;
	}

	/** PHP has no default before a required parameter, so a call gives it. */
	public static function first(size:Int = 7, name:String):String {
		return name + size;
	}

	public static function isLong(length:Int, limit:Int = 10):Bool {
		return length > limit;
	}
}
