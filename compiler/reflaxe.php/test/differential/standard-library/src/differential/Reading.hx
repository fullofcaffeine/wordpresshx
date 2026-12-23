package differential;

typedef Dish = {
	final name:String;
	final price:Int;
}

/** Elements, read where the code has shown that they are there, or with `??`. **/
final class Reading {
	public static function show():Void {
		final lists = "a,b".split(",");
		for (joined in ["", "a", "a,b,c"]) {
			final names = joined == "" ? [] : joined.split(",");
			Steps.print('"$joined" ' + first(names) + last(names) + after(names) + within(names) + numbered(names) + ends(names) + second(names));
			for (index in [-1, 0, 2, 3, 2147483647]) {
				Steps.print("  " + index + " " + (names[index] ?? "none") + at(names, index) + (maybe(names, index) == null ? " null" : " text"));
			}
		}
		Steps.print(cheapest([{name: "tea", price: 3}, {name: "jam", price: 2}]).name + cheapest([]).name);
		Steps.print(names([{name: "tea", price: 3}, {name: "jam", price: 2}]) + names([]));
		Steps.print("numbers " + sum([1, 2, 3]) + " " + [4, 5][1] + " " + numberAt([4], 0) + numberAt([4], 1) + numberAt([4], -1));
		Steps.print("alternating " + [for (index in 0...4) ["odd", "even"][index % 2]].join(" ") + turning(["a", "b"], -1) + turning(["a", "b"], 3));
		for (first in 0...3) {
			for (second in 0...3) {
				Steps.print('either $first $second '
					+ either([{name: "tea", price: 3}, {name: "jam", price: 2}], first, second)
					+ ([4, 5, 6].slice(1)[first] ?? numberAt([8], second)));
			}
		}
		Steps.print("in order " + (Steps.list("a")[Steps.number(1)] ?? Steps.list("b")[Steps.number(0)] ?? Steps.say("unused")));
		Steps.print("guarded " + [for (index in 0...4) if (index < lists.length) lists[index]].join(""));
		Steps.print("parts " + "a=b=c".split("=")[0] + ("a=b=c".split("=")[1] ?? "none") + ("a".split("=")[1] ?? "none"));
		Steps.print("grown " + grown());
		Steps.print("text " + (maybe(["x"], 0) ?? "none") + (maybe(["x"], 1) ?? "none"));
		Steps.print("only once " + (Steps.list("p,q")[Steps.number(1)] ?? Steps.say("unused")) + (Steps.list("p")[1] ?? Steps.say("used")));
	}

	/** The first of two dishes that is there. **/
	static function either(dishes:Array<Dish>, first:Int, second:Int):String {
		final none:Dish = {name: "nothing", price: 0};
		return (dishes[first] ?? dishes[second] ?? none).name;
	}

	static function numberAt(numbers:Array<Int>, index:Int):Int {
		return numbers[index] ?? 7;
	}

	/** The remainder of a negative number is negative, which is no place in a list. **/
	static function turning(names:Array<String>, index:Int):String {
		return names[index % 2] ?? "none";
	}

	static function first(names:Array<String>):String {
		if (names.length == 0) {
			return "-";
		}
		return names[0];
	}

	static function last(names:Array<String>):String {
		return names.length > 0 ? names[names.length - 1] : "-";
	}

	static function after(names:Array<String>):String {
		var text = "";
		for (name in names) {
			if (names.length < 2 || name == names[1]) {
				continue;
			}
			text += name + names[1];
		}
		return text;
	}

	static function within(names:Array<String>):String {
		var text = "";
		var index = 0;
		while (index < 5) {
			final place = index++;
			if (place >= 0 && place < names.length && names[place] != "b") {
				text += names[place];
			}
		}
		return text;
	}

	static function numbered(names:Array<String>):String {
		var text = "";
		for (index in 0...names.length) {
			text += (index + 1) + "." + names[index] + " ";
		}
		return text + [for (index in 0...names.length) names[index]].join("");
	}

	static function ends(names:Array<String>):String {
		return switch (names.length) {
			case 0: "none";
			case 1: names[0];
			case _: names[0] + "-" + names[1];
		}
	}

	static function second(names:Array<String>):String {
		return !(names.length >= 2) ? "" : names[1];
	}

	static function at(names:Array<String>, index:Int):String {
		return index >= 0 && index < names.length ? names[index] : "?";
	}

	static function maybe(names:Array<String>, index:Int):Null<String> {
		final name:Null<String> = names[index];
		return name;
	}

	static function cheapest(dishes:Array<Dish>):Dish {
		final none:Dish = {name: "nothing", price: 0};
		var best = dishes[0] ?? none;
		for (dish in dishes) {
			if (dish.price < best.price) {
				best = dish;
			}
		}
		return best;
	}

	static function names(dishes:Array<Dish>):String {
		if (dishes.length != 2) {
			return "not two";
		}
		return dishes[0].name + (dishes[0].price > dishes[1].price ? ">" : "<") + dishes[1].name;
	}

	static function sum(numbers:Array<Int>):Int {
		var total = 0;
		for (index in 0...numbers.length) {
			total += numbers[index];
		}
		return total + (numbers[9] ?? 100);
	}

	/** A list that only grows keeps the elements it had. **/
	static function grown():String {
		final names = ["a"];
		for (name in ["b", "c"]) {
			names.push(name + names[0]);
		}
		names.sort((left, right) -> left < right ? 1 : left == right ? 0 : -1);
		return names[0] + names.length;
	}
}
