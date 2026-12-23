package differential;

/** Looking for values, and lists made from lists. **/
final class Lists {
	public static function show():Void {
		final names = ["1", "01", "é", "", "1"];
		for (wanted in ["1", "01", "1.0", "é", "É", "", "0"]) {
			Steps.print('find "$wanted" ' + names.indexOf(wanted) + (names.contains(wanted) ? " there" : " missing")
				+ (names.indexOf(wanted) == -1 ? " not" : "") + (names.indexOf(wanted) >= 0 ? " is" : ""));
		}
		sizes([3, 0, -1, 3]);
		if (Steps.list("a,b").contains("b")) {
			Steps.print("found in a call's list");
		}
		if (names.contains(Steps.say("é"))) {
			Steps.print("found a call's text");
		}

		for (start in [-9, -5, -2, 0, 1, 4, 5, 9]) {
			Steps.print('from $start ' + names.slice(start).join("/"));
			for (end in [-9, -5, -2, 0, 1, 4, 5, 9]) {
				Steps.print('  to $end '
					+ names.slice(start, end).join("/")
					+ "|"
					+ names.slice(0, end).join("/")
					+ "|"
					+ names.slice(start, end).length);
			}
		}
		Steps.print("written " + names.slice(1, 3).join("/") + "|" + names.slice(3, 1).length + "|" + names.slice(-2, -1).join("/") + "|"
			+ names.slice(1, -9).length + "|" + names.slice(-3, 4).join("/") + "|" + names.slice(2, -1).join("/"));

		Steps.print("joined " + names.concat(["x"]).concat([]).join("/") + " " + names.length);
		Steps.print("in order " + Steps.list("a,b").concat(Steps.list("c")).join(""));

		Steps.print("starred " + names.filter(name -> name != "").map(name -> "*" + name).join(" "));
		Steps.print("written out " + [for (name in names) if (name != "1") name + "!"].join(" "));
		Steps.print("even " + [for (number in 0...7) if (number % 2 == 0) "n" + number].join(" "));
		Steps.print("lengths " + total(names.map(name -> name.length)) + " " + names.slice(1).map(name -> name + ".").join(""));
		final suffix = "s";
		Steps.print("captured " + names.map(function(name) {
			if (name == "") {
				return suffix;
			}
			return name + suffix;
		}).join(","));
		Steps.print("blocks " + names.filter(name -> {
			return name != "";
		}).map(name -> {
			if (name == "1") {
				return "one";
			}
			return name;
		}).join(","));
		Steps.print("order " + ["a", "b"].map(name -> Steps.say(name)).filter(name -> name != "a").join(","));
		Steps.print("inside " + names.map(name -> names.filter(other -> other == name).length + "").join(","));

		Steps.print("own " + own(["a", "b", "c"]) + " " + reversed(names).join("/") + " " + names.join("/"));
	}

	static function sizes(sizes:Array<Int>):Void {
		Steps.print("sizes "
			+ sizes.indexOf(3)
			+ sizes.indexOf(-1)
			+ sizes.indexOf(7)
			+ (sizes.contains(0) ? "y" : "n")
			+ (sizes.contains(1) ? "y" : "n"));
	}

	static function total(numbers:Array<Int>):Int {
		var sum = 0;
		for (number in numbers) {
			sum += number;
		}
		return sum;
	}

	/** Each function gives a new list, so changing it changes no other one. **/
	static function own(names:Array<String>):String {
		final first = names.copy();
		final part = first.slice(0);
		part.push("d");
		final both = first.concat([]);
		both.reverse();
		final kept = first.filter(name -> part.contains(name));
		kept.push("e");
		first.push("f");
		final pieces = first.join("-").split("-");
		pieces.push("g");
		pieces.reverse();
		return [first.join(""), part.join(""), both.join(""), kept.join(""), pieces.join("")].join(" ");
	}

	static function reversed(names:Array<String>):Array<String> {
		final own = names.copy();
		for (_ in 0...3) {
			own.reverse();
		}
		return own;
	}
}
