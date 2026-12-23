package differential;

/** What a list says about itself. **/
typedef Digest = {
	final title:String;
	final count:Int;
}

typedef Dish = {
	final name:String;
	final minutes:Int;
	final open:Bool;
}

@:structInit final class Badge {
	public final label:String;
	public final size:Int = 3;
}

/**
	Methods that return a list or a record, locals that hold one, and `push`
	on a list its method made. In Haxe two names share one list and in PHP
	each has its own copy, so `Sharing` holds the programs nearest to that
	difference that still compile. The semantic-matrix negatives `list-*` hold
	those that would print something else in PHP. `expected` holds the
	generated PHP, reviewed by hand.
**/
final class Main {
	public static function main():Void {
		final names = ["soup", "", "tea", "stew"];
		Sys.println("filled " + Lists.filled(names).join(","));
		Sys.println("filled from none " + Lists.filled([]).length);
		Sys.println("first " + Lists.first(Lists.filled(names), 2).join(","));
		Sys.println("starred " + Lists.starred(Lists.first(names, 1)).join(","));
		Sys.println("chosen " + Lists.chosen(true).join(",") + " " + Lists.chosen(false).length);
		Sys.println("sized " + Lists.sized(0).length + Lists.sized(1).join("") + Lists.sized(7).join(""));
		Sys.println("lengths " + Lists.sum(Lists.lengths(names)) + " " + Lists.sum([]));
		Sys.println("squares " + Lists.sum(Lists.squares(4)) + " " + Lists.squares(0).length);
		Sys.println("wrapped " + Lists.sum(Lists.pair(2147483647)));
		Sys.println("down " + Lists.down(3).join(","));
		Sys.println("rows " + Lists.rows(2).join(";"));
		for (name in Lists.filled(names)) {
			Sys.println("- " + name);
		}

		final digest = Records.digest(Lists.filled(names));
		Sys.println(digest.title + " (" + digest.count + ")");
		Sys.println(Records.digest([]).title + " (" + Records.digest([]).count + ")");
		Sys.println(Records.same(digest).title);
		Sys.println(Records.larger(digest, {title: "none", count: 0}).title);
		final dishes = Records.dishes(names, 20);
		Sys.println("dishes " + dishes.length + " " + Records.titles(dishes));
		Sys.println("open " + Records.titles(Records.open(dishes)));
		Sys.println("quick " + Records.titles(Records.quick(names)));
		Sys.println("longest " + Records.longest(dishes).name + " " + Records.longest([]).name);
		for (badge in Records.badges(["a", "b"])) {
			Sys.println(badge.label + badge.size);
		}
		Sys.println(new Menu("lunch").digest().title + new Menu("dinner").parts().join("/"));

		Sys.println("copied " + Sharing.copied(names));
		Sys.println("early " + Sharing.early(names, true) + " " + Sharing.early(names, false));
		Sys.println("reset " + Sharing.reset(5));
		Sys.println("kept " + Sharing.kept());
		Sys.println("swapped " + Sharing.swapped());
		Sys.println("own answer " + Sharing.ownAnswer());
		Sys.println("own value " + Sharing.ownValue());
		Sys.println("grown " + Sharing.grown());
		Sys.println("looped copy " + Sharing.loopedCopy());
		Sys.println("numbers " + Sharing.numbers());
		Sys.println("after a throw " + Sharing.afterThrow());
		Sys.println("another record " + Sharing.anotherRecord({title: "a", count: 2}));
		Sys.println("names " + names.length);
	}
}

/** Says when it runs, so the output also shows the order. **/
final class Steps {
	public static function say(value:String):String {
		Sys.println("  step " + value);
		return value;
	}
}

final class Lists {
	/** The names that are not empty. **/
	public static function filled(names:Array<String>):Array<String> {
		final kept = [];
		for (name in names) {
			if (name != "") {
				kept.push(name);
			}
		}
		return kept;
	}

	public static function first(names:Array<String>, most:Int):Array<String> {
		final kept:Array<String> = [];
		for (name in names) {
			if (kept.length == most) {
				return kept;
			}
			kept.push(name);
		}
		return kept;
	}

	public static function starred(names:Array<String>):Array<String> {
		return [for (name in names) "*" + name];
	}

	public static function chosen(all:Bool):Array<String> {
		return all ? [Steps.say("one"), Steps.say("two")] : [];
	}

	public static function sized(size:Int):Array<String> {
		return switch (size) {
			case 0: [];
			case 1: ["one"];
			case _:
				final text = "many";
				[text, text];
		}
	}

	public static function lengths(names:Array<String>):Array<Int> {
		return [for (name in names) name.length];
	}

	public static function squares(count:Int):Array<Int> {
		final result:Array<Int> = [];
		var index = 0;
		while (result.length < count) {
			result.push(index * index);
			index++;
		}
		return result;
	}

	public static function pair(number:Int):Array<Int> {
		return [number, 1];
	}

	public static function sum(numbers:Array<Int>):Int {
		var total = 0;
		for (number in numbers) {
			total += number;
		}
		return total;
	}

	/** A method that is given no list returns one that nobody else has, so the caller may add to it. **/
	public static function down(from:Int):Array<String> {
		if (from == 0) {
			return ["end"];
		}
		final rest = down(from - 1);
		rest.push("up " + from);
		return rest;
	}

	/** Each pass makes a new row. **/
	public static function rows(count:Int):Array<String> {
		final rows:Array<String> = [];
		for (row in 0...count) {
			final cells:Array<String> = [];
			for (column in 0...3) {
				if (column > row + 1) {
					break;
				}
				cells.push(row + "." + column);
			}
			rows.push(cells.join(" "));
		}
		return rows;
	}
}

final class Records {
	public static function digest(names:Array<String>):Digest {
		if (names.length == 0) {
			return {title: "Nothing", count: 0};
		}
		return {title: names.join(" & "), count: names.length};
	}

	public static function same(digest:Digest):Digest {
		return digest;
	}

	public static function larger(left:Digest, right:Digest):Digest {
		return left.count >= right.count ? left : right;
	}

	public static function dishes(names:Array<String>, minutes:Int):Array<Dish> {
		final dishes:Array<Dish> = [];
		for (name in names) {
			final dish:Dish = {name: name, minutes: minutes + name.length, open: name != ""};
			dishes.push(dish);
		}
		return dishes;
	}

	public static function quick(names:Array<String>):Array<Dish> {
		return [for (name in names) {name: name + "!", minutes: 1, open: true}];
	}

	public static function open(dishes:Array<Dish>):Array<Dish> {
		final kept:Array<Dish> = [];
		for (dish in dishes) {
			if (dish.open) {
				kept.push(dish);
			}
		}
		return kept;
	}

	public static function longest(dishes:Array<Dish>):Dish {
		var longest:Dish = {name: "none", minutes: 0, open: false};
		for (dish in dishes) {
			if (dish.minutes > longest.minutes) {
				longest = dish;
			}
		}
		return longest;
	}

	public static function titles(dishes:Array<Dish>):String {
		return [for (dish in dishes) dish.name + ":" + dish.minutes].join(",");
	}

	public static function badges(labels:Array<String>):Array<Badge> {
		final badges:Array<Badge> = [for (label in labels) {label: label}];
		badges.push({label: "last", size: 9});
		return badges;
	}
}

final class Menu {
	final name:String;

	public function new(name:String) {
		this.name = name;
	}

	public function parts():Array<String> {
		return ["menu", name];
	}

	public function digest():Digest {
		return {title: parts().join(" "), count: parts().length};
	}
}

final class Sharing {
	/** A `throw` that only reads a list takes no name from it. */
	public static function afterThrow():String {
		final sizes = [3, 4];
		try {
			throw new haxe.Exception("n" + sizes.length);
		} catch (error:haxe.Exception) {
			sizes.push(5);
		}
		sizes.push(6);
		return sizes.length + " " + sizes[2];
	}

	/** A copy may change; the list it was made from does not. **/
	public static function copied(names:Array<String>):String {
		final own = names.copy();
		own.push("pie");
		return names.length + " " + own.length;
	}

	/** The list has a second name only on the way that returns it. **/
	public static function early(names:Array<String>, stop:Bool):String {
		return Std.string(taken(names, stop).length);
	}

	static function taken(names:Array<String>, stop:Bool):Array<String> {
		final own = names.copy();
		if (stop) {
			return own;
		}
		own.push("more");
		return own;
	}

	/** A new list for the same local; the text of the old one is kept. **/
	public static function reset(count:Int):String {
		var line:Array<String> = [];
		var text = "";
		for (index in 0...count) {
			if (line.length == 2) {
				text += line.join("+") + ";";
				line = [];
			}
			line.push(Std.string(index));
		}
		return text + line.join("+");
	}

	/** `last` keeps the list of an earlier pass, and the next pass changes another one. **/
	public static function kept():String {
		var last:Array<String> = [];
		for (index in 0...3) {
			final row = ["row"];
			row.push(Std.string(index));
			if (index == 1) {
				last = row;
				continue;
			}
			row.push("end");
		}
		return last.join(" ");
	}

	/** Two names for one list are the same as two lists while neither changes. **/
	public static function swapped():String {
		var left = ["l"];
		var right = ["r", "r"];
		final held = left;
		left = right;
		right = held;
		return left.join("") + right.join("") + held.length;
	}

	/** A method that returns no list keeps none, so the list may change afterwards. **/
	public static function ownAnswer():String {
		final names = ["a"];
		names.push(Lists.first(names, 9).join("") + Records.digest(names).count);
		names.push(Records.digest(names).title);
		return names.join(",");
	}

	/** The value is evaluated before the list changes. **/
	public static function ownValue():String {
		var count = 4;
		final names = [Steps.say("first")];
		names.push(names.join("") + names.length);
		names.push(Steps.say("last") + count++ + names.length);
		return names.join(",") + count;
	}

	/** Haxe reads the end of the range once, and the length of the while loop on each pass. **/
	public static function grown():String {
		final names = ["a", "b"];
		for (index in 0...names.length) {
			names.push("c" + index);
		}
		while (names.length < 6) {
			names.push("d");
		}
		do {
			names.push("e");
		} while (names.length < 3);
		return names.join("");
	}

	public static function loopedCopy():String {
		final names = ["a", "b"];
		for (name in names.copy()) {
			names.push(name + name);
		}
		return names.join(",");
	}

	/** An index is known to be inside the list, because a push only adds to it. **/
	public static function numbers():String {
		final sizes = [1, 2];
		for (index in 0...2) {
			sizes.push(index);
		}
		sizes[1] = 7;
		final shared = sizes;
		return shared[1] + " " + shared.length;
	}

	/** The end of the range and the subject of the switch belong to the first record. **/
	public static function anotherRecord(digest:Digest):String {
		var text = "";
		for (index in 0...digest.count) {
			digest = {title: "b", count: 9};
			text += index;
		}
		switch (digest.title) {
			case "b":
				digest = {title: "c", count: 1};
				text += "b";
			case "c":
				text += "wrong";
			case _:
		}
		return text + digest.title;
	}
}
