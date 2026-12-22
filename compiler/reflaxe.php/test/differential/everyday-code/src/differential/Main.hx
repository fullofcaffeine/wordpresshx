package differential;

/**
	The statements and values that ordinary helper code is made of: `++` and
	`+=`, an `if` without `else`, comparisons kept as a Bool, a conditional
	Int, an Int joined to text, `for` over a range or a list, `while`,
	`do`-`while`, a local that gets its value later, `switch`, default
	arguments, methods with parameters of any types whatever they return, and
	calls whose result is not used. `Steps.say` prints when it runs, so the output also shows the
	order in which each side is evaluated, and how often. `expected` holds the PHP
	of the counting, loop, list, repeating, switch, default, signature, call and object classes, reviewed by hand, and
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

		Sys.println("joined " + Listing.joined(["a", "b", "c"]) + ", " + Listing.joined([]) + ", " + Listing.joined(["only"]));
		Sys.println("menu " + Listing.menu([
			{title: "Soup", minutes: 40, open: true},
			{title: "Tea", minutes: 5, open: false}
		]) + Listing.menu([]));
		Sys.println("rooms " + Listing.rooms([{name: "hall"}, {name: "attic", seats: 3}]));
		Sys.println("sizes " + Listing.sizes(7));
		Sys.println("written "
			+ Listing.written("z", 5, true)
			+ ", "
			+ Listing.pair({title: "x", minutes: 1, open: true}, {title: "y", minutes: 2, open: true}));
		Sys.println("computed " + Listing.computed(3));
		Sys.println("some " + Listing.some(["a", "skip", "b", "stop", "c"]));
		Sys.println("found "
			+ Listing.position(["a", "b", "b"], "b")
			+ ", "
			+ Listing.position(["a"], "b")
			+ ", "
			+ Listing.position([], "b"));
		Sys.println("grid " + Listing.grid(["a", "b"], ["1", "2", "3"]));
		Sys.println("again " + Listing.again(["a", "b"]));
		Sys.println("changed " + Listing.changed(["a", "b"]));
		Sys.println("captured " + Listing.captured(["a", "b"], "-"));
		Sys.println("in a closure " + Listing.inClosure("q"));
		Sys.println("numbered "
			+ Listing.numbered(3)
			+ ", "
			+ Listing.numbered(0)
			+ ", "
			+ Listing.numbered(-4)
			+ ", "
			+ Listing.numbered(1));
		Sys.println("between " + Listing.between(-2, 2) + ", " + Listing.between(2, -2) + ", " + Listing.between(2, 2) + ", "
			+ Listing.between(2147483645, 2147483647) + ", " + Listing.between(-2147483648, -2147483646));
		Sys.println("constant ends " + Listing.constantEnds());
		Sys.println("measured " + Listing.measured("four", [{title: "x", minutes: 1, open: true}], {title: "y", minutes: 2, open: true}));
		Sys.println("only when asked " + Listing.onlyWhenAsked(2, false) + ", " + Listing.onlyWhenAsked(2, true));
		Sys.println("triangle " + Listing.triangle(3));
		Sys.println("mapped " + Listing.mapped(4, true));
		Sys.println("unread " + Listing.unread(["a", "b"], 2));
		Sys.println("passed " + Listing.passed(3));

		Sys.println("countdown " + Repeating.countdown(3) + ", " + Repeating.countdown(0) + ", " + Repeating.countdown(-2));
		Sys.println("wrapped " + Repeating.wrapped(-2147483648) + ", " + Repeating.wrappedUp(2147483646));
		Sys.println("before " + Repeating.before(3) + ", " + Repeating.before(1));
		Sys.println("odd " + Repeating.odd(9));
		Sys.println("both ends " + Repeating.bothEnds(0, 5));
		Sys.println("asked " + Repeating.asked(3));
		Sys.println("nested " + Repeating.nested(2));
		Sys.println("while true " + Repeating.whileOpen(3, true) + ", " + Repeating.whileOpen(3, false));
		Sys.println("at least once " + Repeating.atLeastOnce(3) + ", " + Repeating.atLeastOnce(-3));
		Sys.println("do and leave " + Repeating.leaving(9) + ", " + Repeating.leaving(6));
		Sys.println("do and count " + Repeating.counting(3) + ", " + Repeating.counting(0) + ", " + Repeating.countingFirst(3) + ", "
			+ Repeating.countingFirst(1));
		Sys.println("do and wrap " + Repeating.countingWrapped(-2147483647));
		Sys.println("do inside " + Repeating.inside(2));
		Sys.println("do and ask " + Repeating.askingAfter(2));
		Sys.println("padded " + Repeating.padded("a", 4) + ", " + Repeating.padded("abcde", 4));
		Sys.println("later " + Repeating.later(1) + ", " + Repeating.later(2) + ", " + Repeating.later(3));
		Sys.println("later in a loop " + Repeating.laterInLoop(3));
		Sys.println("later or never " + Repeating.laterOrNever(4) + ", " + Repeating.laterOrNever(0));
		Sys.println("later and leaving " + Repeating.laterAndLeaving(5));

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

		Sys.println("widths " + Signatures.width(2147483647, true) + ", " + Signatures.width(3, false));
		Sys.println("lengths " + Signatures.longest("title", 3, false) + ", " + Signatures.longest("", 3, true));
		Sys.println(Signatures.word(Signatures.fits(5, "title")) + Signatures.word(Signatures.fits(4, "title"))
			+ Signatures.word(Signatures.isPage("page", true, 0)));
		Sys.println(Signatures.name() + Signatures.count() + (Signatures.isOpen() ? "!" : "?"));
		Sys.println("defaults " + Signatures.padded("a") + ", " + Signatures.padded("a", 4) + ", " + Signatures.padded("a", true) + ", "
			+ Signatures.padded("a", 4, false));
		Sys.println("skipped " + Signatures.word(Signatures.limited("abc")) + Signatures.word(Signatures.limited(5, "abc")));
		Sys.println("record "
			+ Signatures.weight({title: "Soup", minutes: 40, open: true}, 2)
			+ ", "
			+ (Signatures.isQuick({title: "Tea", minutes: 5, open: false}, 5) ? "quick" : "slow"));
		Sys.println("lists "
			+ Signatures.places([{title: "a", minutes: 1, open: true}, {title: "b", minutes: 2, open: false}], 10)
			+ ", "
			+ (Signatures.isList(["x", "y"], "-", "x-y") ? "same" : "other"));
		Sys.println("nullable " + Signatures.orElse(null, "none") + ", " + Signatures.orElse("some", "none") + ", " + Signatures.known(2, null) + ", "
			+ Signatures.known(2, "a" + 1));
		Sys.println(Signatures.chosen(null, "right") == null ? "nothing" : "something");
		Sys.println(Signatures.chosen("left", null) == null ? "nothing" : "something");
		Sys.println(Signatures.found(3, "three") == null ? "nothing" : "something");
		Sys.println(Signatures.found(0, "zero") == null ? "nothing" : "something");
		Sys.println("factorial " + Signatures.factorial(5, "") + ", " + Signatures.factorial(20, "x"));

		Calling.ordered(1, "a", true);
		Calling.nothing();
		Calling.early(0, "zero");
		Calling.early(7, "seven");
		Calling.branches(1, false);
		Calling.branches(2, true);
		Calling.repeated(3);
		Signatures.width(Steps.say(50), Signatures.fits(Steps.say(51), "x"));
		Sys.println("counted " + Calling.counted(2147483647));
		Sys.println(Calling.passed(4));
		Sys.println(Calling.shouted("quiet"));
		Sys.println("asked " + Calling.asked(2) + ", " + Calling.asked(3));

		Sys.println(Signatures.word(null == Signatures.found(0, "zero")) + Signatures.word(null != Signatures.inferred(1))
			+ Signatures.word(Signatures.inferred(0) == null));

		final ticket = new Ticket("Show");
		ticket.announce(2, true);
		ticket.priced(Steps.say(60), "EUR");
		Sys.println(ticket.name() + " " + ticket.priced(3, "USD") + " " + ticket.seats(2, true) + " " + ticket.seats(2, false));
		Sys.println(Signatures.word(ticket.isFor("Show", 1)) + Signatures.word(ticket.isFor("Play", 1)));
		Sys.println(ticket.kind(3, "x") == null ? "nothing" : "something");
		Sys.println(ticket.kind(0, null) == null ? "nothing" : "something");
		Sys.println(ticket.listed(["a", "b"], {title: "Soup", minutes: 4, open: true}, [{title: "b", minutes: 2, open: false}])
			+ " "
			+ ticket.first("z")
			+ " "
			+ ticket.first(5, "z"));
		final seat = new Seat("", "Row");
		new Seat("A", "Row").show(seat.label());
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

@:structInit
final class Room {
	public final name:String;
	public final seats:Int = 12;
}

/** `for` over a list as a statement, and a comprehension over a range or over any list. **/
final class Listing {
	public static function joined(names:Array<String>):String {
		var text = "<";
		for (name in names) {
			text += name + ";";
		}
		return text + ">";
	}

	public static function menu(dishes:Array<Dish>):String {
		var text = "";
		for (dish in dishes) {
			if (dish.open)
				text += dish.title + " " + dish.minutes + ". ";
		}
		return text;
	}

	public static function rooms(rooms:Array<Room>):String {
		var seats = 0;
		for (room in rooms)
			seats += room.seats;
		return seats + " in " + [for (room in rooms) room.name].join(", ");
	}

	/** An Array<Int> is changed before and after the loop, never in it. */
	public static function sizes(last:Int):String {
		final sizes = [1, 2, last];
		sizes.push(9);
		sizes[0] = 8;
		var sum = 0;
		for (size in sizes) {
			sum += size;
		}
		sizes.push(sum);
		return sizes[4] + ": " + [for (size in sizes) size + 1 + ""].join("+");
	}

	/** Lists that are written in the loop. */
	public static function written(name:String, size:Int, open:Bool):String {
		var text = "";
		for (part in ["a", name, Signatures.name()])
			text += part;
		for (part in [1, size, size * 2])
			text += part + ",";
		for (part in [false, open])
			text += part ? "y" : "n";
		return text + [for (part in [size, 0]) "#" + part].join("") + [for (part in [open, false]) part ? "Y" : "N"].join("");
	}

	public static function pair(first:Dish, second:Dish):String {
		var text = "";
		for (dish in [first, second])
			text += dish.title + dish.minutes;
		return text;
	}

	/** The whole list has its values before the first pass. */
	public static function computed(count:Int):String {
		var text = "";
		for (size in [Steps.say(30), Steps.say(count)])
			text += Steps.say(size + 1) + ";";
		return text;
	}

	public static function some(names:Array<String>):String {
		var text = "";
		for (name in names) {
			switch (name) {
				case "skip":
					continue;
				case "stop":
					break;
				case _:
					text += name;
			}
			text += ".";
		}
		return text;
	}

	public static function position(names:Array<String>, wanted:String):Int {
		var index = 0;
		for (name in names) {
			if (name == wanted)
				return index;
			index++;
		}
		return -1;
	}

	public static function grid(rows:Array<String>, columns:Array<String>):String {
		var text = "";
		for (row in rows) {
			for (column in columns) {
				if (column == "2" && row == "a")
					break;
				for (other in rows)
					text += row + column + other + " ";
			}
			text += "|";
		}
		return text;
	}

	/** After a loop, the name of its variable is free, also for another type. */
	public static function again(names:Array<String>):String {
		var text = "";
		for (item in names)
			text += item;
		for (item in 0...2)
			text += item;
		for (item in [true])
			text += item ? "!" : "?";
		final item = names.join("/");
		return text + item;
	}

	/** The loop's variable is a copy, so its change does not reach the list. */
	public static function changed(names:Array<String>):String {
		var text = "";
		for (name in names) {
			name += "x";
			text += name;
		}
		return text + names.join("");
	}

	/** Each closure has the value of its own pass. */
	public static function captured(names:Array<String>, mark:String):String {
		var text = "";
		for (name in names) {
			final marked = (before:String) -> before + name + mark;
			text += marked("<") + marked(">");
		}
		return text;
	}

	public static function inClosure(mark:String):String {
		final repeated = (before:String) -> {
			var text = before;
			for (name in ["a", "b"])
				text += name + mark;
			var left = 2;
			while (left-- > 0)
				text += left;
			do
				text += mark while (text.length < 9);
			return text;
		};
		return repeated("-") + repeated("+");
	}

	public static function numbered(count:Int):String {
		return "(" + [for (index in 0...count) "no. " + index].join(", ") + ")";
	}

	public static function between(first:Int, last:Int):String {
		return "(" + [for (index in first...last) index + ""].join(" ") + ")" + [for (_ in first...last - 1) "."].join("");
	}

	public static function constantEnds():String {
		return [for (index in 1...4) index + "" + index].join(" ") + [for (index in -1...1) "/" + index].join("");
	}

	public static function measured(text:String, dishes:Array<Dish>, dish:Dish):String {
		return [for (_ in 0...text.length) "t"].join("") + [for (_ in 0...dishes.length) "d"].join("") + [for (_ in 0...dish.minutes) "m"].join("");
	}

	/** Its steps run in their place in the text, and only if the branch is chosen. */
	public static function onlyWhenAsked(count:Int, asked:Bool):String {
		return Steps.say(1) + (asked ? [for (index in 0...count) "=" + Steps.say(index + 40)].join("") : "no") + Steps.say(2);
	}

	public static function triangle(rows:Int):String {
		return [for (row in 0...rows) row + [for (_ in 0...row + 1) "*"].join("")].join(";");
	}

	/** The text reads locals of each kind, a list of Int among them. */
	public static function mapped(count:Int, open:Bool):String {
		final sizes = [count, 1];
		return [
			for (index in 0...count - 1)
				(open ? index : count) + "=" + sizes[0] + [for (size in sizes) size * index + ""].join("+")
		].join(",");
	}

	/** Loops inside each other may all use `_`, which nothing reads. */
	public static function unread(names:Array<String>, count:Int):String {
		var text = "";
		for (_ in names) {
			for (_ in 0...count) {
				for (_ in names)
					text += "*";
				text += [for (_ in 0...count) "."].join("");
			}
			for (_ in 0...text.length - 10)
				text += "-";
			text += "|";
		}
		return text;
	}

	public static function passed(count:Int):String {
		return joined([for (index in 0...count) "p" + index]) + between(0, count);
	}
}

/** `while` with a change in its condition, `do`-`while`, and a local that gets its value later. **/
final class Repeating {
	public static function countdown(count:Int):String {
		var text = "";
		while (count-- > 0) {
			text += count;
		}
		return text + "/" + count;
	}

	/** The last change is past the smallest Int. */
	public static function wrapped(count:Int):Int {
		var passes = 0;
		while (count-- > 0)
			passes++;
		return passes + count;
	}

	public static function wrappedUp(count:Int):String {
		var passes = 0;
		while (++count > 0)
			passes++;
		return passes + "/" + count;
	}

	public static function before(count:Int):String {
		var text = "";
		while (--count != 0) {
			text += count;
		}
		return text + "/" + count;
	}

	/** `continue` runs the condition, and its change, again. */
	public static function odd(count:Int):String {
		var text = "";
		while (count-- > 0) {
			if (count % 2 == 0)
				continue;
			if (count == 3)
				break;
			text += count;
		}
		return text + "/" + count;
	}

	public static function bothEnds(low:Int, high:Int):String {
		var text = "";
		while (low++ < high--) {
			text += low + "-" + high + " ";
		}
		return text + low + "/" + high;
	}

	public static function asked(count:Int):String {
		var text = "";
		while (Steps.say(count--) > Steps.say(1) && text != "stop") {
			text += count;
		}
		return text + "/" + count;
	}

	public static function nested(count:Int):String {
		var text = "";
		while (count-- > 0) {
			var inner = 2;
			while (inner-- > 0)
				text += count + "" + inner + " ";
		}
		return text;
	}

	public static function whileOpen(count:Int, open:Bool):String {
		while (!(count-- <= 0 || !open)) {
			open = count != 1;
		}
		return "=" + count;
	}

	public static function atLeastOnce(count:Int):String {
		var text = "";
		do {
			final shown = count * 2;
			text += shown + " ";
			count--;
		} while (count > 0);
		final shown = "end";
		return text + shown;
	}

	/** `continue` goes to the condition, not to the start of the body. */
	public static function leaving(count:Int):String {
		var text = "";
		do {
			count--;
			if (count % 2 == 0)
				continue;
			if (count == 3)
				break;
			text += count;
		} while (count > 0);
		return text + "/" + count;
	}

	public static function counting(count:Int):String {
		var text = "";
		do {
			text += count;
			if (count == 2)
				break;
		} while (count-- > 0);
		return text + "/" + count;
	}

	public static function countingFirst(count:Int):String {
		var text = "";
		do {
			for (index in 0...3) {
				if (index == 1)
					continue;
				text += index;
			}
		} while (--count > 0);
		return text + "/" + count;
	}

	public static function countingWrapped(count:Int):String {
		var passes = 0;
		do {
			passes++;
		} while (count-- < 0);
		return passes + "/" + count;
	}

	public static function inside(count:Int):String {
		var text = "";
		do {
			var inner = count;
			do {
				text += inner;
			} while (--inner > 0);
			text += ";";
			count--;
		} while (count > 0);
		return text;
	}

	public static function askingAfter(count:Int):Int {
		do {
			Steps.say(count * 10);
		} while (Steps.say(--count) > 0);
		return count;
	}

	public static function padded(text:String, length:Int):String {
		do
			text += "-" while (text.length < length);
		return text;
	}

	public static function later(count:Int):String {
		var size:Int;
		var name:String;
		var open:Bool;
		if (count == 1) {
			size = 10;
		} else {
			size = count;
		}
		switch (count) {
			case 1:
				name = "one";
				open = true;
			case 2:
				name = "two";
				open = false;
			case _:
				name = "more";
				open = size > 2;
		}
		size++;
		return name + size + (open ? "!" : "?");
	}

	public static function laterInLoop(count:Int):String {
		var text = "";
		for (index in 0...count) {
			var shown:Int;
			if (index == 1)
				shown = 5;
			else
				shown = index;
			text += shown;
		}
		return text;
	}

	/** A do-while that is left only after the outer local has a value; the inner one ends with each pass. */
	public static function laterAndLeaving(count:Int):String {
		var text = "";
		var last:Int;
		do {
			var shown:String;
			last = count;
			if (count == 1) {
				break;
			}
			count--;
			if (count == 3) {
				continue;
			}
			if (count > 2) {
				shown = "many";
			} else {
				shown = "few";
			}
			text += shown + " ";
		} while (last > 0);
		return text + last;
	}

	public static function laterOrNever(count:Int):String {
		var last:Int;
		if (count > 0)
			last = count - 1;
		else
			return "none";
		do {
			count = last--;
		} while (count > 2);
		return last + "";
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

typedef Dish = {
	final title:String;
	final minutes:Int;
	final open:Bool;
}

/** Each method takes the types it needs, whatever it returns. **/
final class Signatures {
	public static function width(columns:Int, wide:Bool):Int {
		return wide ? columns + 1 : columns;
	}

	public static function longest(title:String, least:Int, wide:Bool):Int {
		final length = title.length > least ? title.length : least;
		return width(length, wide);
	}

	public static function fits(columns:Int, title:String):Bool {
		return title.length <= columns;
	}

	public static function isPage(kind:String, open:Bool, parent:Int):Bool {
		return kind == "page" && open && parent == 0;
	}

	public static function word(flag:Bool):String {
		return flag ? "yes " : "no ";
	}

	public static function name():String {
		return "Quiet";
	}

	public static function count():Int {
		return 3;
	}

	public static function isOpen():Bool {
		return count() > 2;
	}

	public static function padded(text:String, columns:Int = 2, wide:Bool = false):Int {
		return width(text.length + columns, wide);
	}

	/** PHP has no default before a required parameter, so a call gives it. */
	public static function limited(most:Int = 2, text:String):Bool {
		return text.length > most;
	}

	public static function weight(dish:Dish, factor:Int):Int {
		return dish.minutes * factor + dish.title.length;
	}

	public static function isQuick(dish:Dish, most:Int):Bool {
		return !dish.open && dish.minutes <= most;
	}

	public static function places(dishes:Array<Dish>, each:Int):Int {
		return dishes.length * each;
	}

	public static function isList(names:Array<String>, separator:String, expected:String):Bool {
		return names.join(separator) == expected;
	}

	public static function orElse(text:Null<String>, other:String):String {
		return text == null ? other : "text";
	}

	public static function known(count:Int, text:Null<String>):Int {
		return text != null ? count : -count;
	}

	public static function chosen(left:Null<String>, right:Null<String>):Null<String> {
		return left == null ? right : left;
	}

	public static function found(count:Int, text:String):Null<String> {
		if (count == 0) {
			return null;
		}
		return text;
	}

	/** Haxe infers the return type. */
	public static function inferred(count:Int) {
		final text = count > 0 ? "text" : null;
		return text;
	}

	/** Wraps at 32 bits, and calls itself. */
	public static function factorial(count:Int, mark:String):Int {
		return count < 2 ? 1 : count * factorial(count - 1, mark);
	}
}

/** Calls as statements: of Void methods, and of methods whose result is not used. **/
final class Calling {
	/** The arguments run from left to right, once, before the method. */
	public static function ordered(count:Int, name:String, open:Bool):Void {
		both(Steps.say(count), Signatures.fits(Steps.say(count + 1), name), Steps.say(count + 2));
		Steps.say(count + 3);
	}

	static function both(first:Int, fits:Bool, last:Int):Void {
		Steps.say(fits ? first * 10 : last * 10);
	}

	public static function nothing():Void {}

	public static function early(count:Int, name:String):Void {
		if (count == 0) {
			return;
		}
		Steps.say(count + name.length);
	}

	public static function branches(count:Int, open:Bool):Void {
		if (open) {
			nothing();
			Steps.say(20);
		} else
			Steps.say(21);
		switch (count) {
			case 1:
				Steps.say(22);
			case _:
				early(23, "");
		}
		open ? Steps.say(24) : unchanged(25);
	}

	static function unchanged(count:Int):Int {
		return count;
	}

	public static function repeated(count:Int):Void {
		for (index in 0...count) {
			early(index, "ab");
		}
	}

	/** The call gets the old value, and the next line reads the new one. */
	public static function counted(count:Int):Int {
		Steps.say(count++);
		Steps.say(count);
		return count;
	}

	public static function passed(count:Int):String {
		final wide = Signatures.fits(count, "four");
		return Defaults.label(Signatures.name(), Signatures.width(count, wide), Signatures.isOpen(), Signatures.word(wide));
	}

	/** Ends with a call of a Void method, as a method in one expression does. */
	public static function shouted(text:String):String {
		say(text, 1);
		return text + "!";
	}

	static function say(text:String, times:Int):Void
		repeated(text.length > 3 ? times + 1 : times);

	/** The right side runs only when it decides the result. */
	public static function asked(count:Int):String {
		return Signatures.fits(count, "abc") && Signatures.isPage("page", Steps.say(count) == 3, 0) ? "yes" : "no";
	}
}

final class Ticket {
	final title:String;

	public function new(title:String) {
		this.title = title;
	}

	public function name():String {
		return title;
	}

	public function priced(price:Int, currency:String, tax:Int = 1):String {
		return title + ": " + (price + tax) + " " + currency;
	}

	public function seats(rows:Int, wide:Bool):Int {
		return Signatures.width(rows * title.length, wide);
	}

	public function isFor(other:String, least:Int):Bool {
		return title == other && seats(1, false) > least;
	}

	public function kind(count:Int, text:Null<String>):Null<String> {
		return count > 0 ? text : null;
	}

	public function listed(names:Array<String>, dish:Dish, dishes:Array<Dish>):String {
		return title + names.join("+") + dish.minutes + dishes.length;
	}

	public function first(size:Int = 7, name:String):String {
		return name + size;
	}

	public function announce(times:Int, open:Bool):Void {
		for (_ in 0...times) {
			Steps.say(seats(times, open));
		}
	}
}

/** Each way through the constructor sets every field before it uses the object. **/
final class Seat {
	final name:String;
	final row:String;

	public function new(name:String, row:String) {
		if (name == "") {
			this.name = "free";
		} else {
			this.name = name;
		}
		this.row = this.name + row;
		show("made");
	}

	public function label():String {
		return name + "/" + row;
	}

	public function show(text:String):Void {
		Steps.say((text + label()).length);
	}
}
