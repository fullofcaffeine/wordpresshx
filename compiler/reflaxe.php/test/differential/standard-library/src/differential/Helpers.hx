package differential;

import haxe.ds.ArraySort;

using StringTools;

typedef Card = {
	final title:String;
	final minutes:Int;
	final featured:Bool;
}

/** Small helpers as a theme or plugin has them. **/
final class Helpers {
	public static function show():Void {
		Steps.print(excerpt("  A short text.  ", 20));
		Steps.print(excerpt("Übergrößenträger and other long words", 16));
		Steps.print(excerpt("Unbreakable", 4));
		Steps.print(slug("  Crème Brûlée, twice! "));
		Steps.print(slug("--"));
		Steps.print(initials("ada  king lovelace") + "|" + initials("émile") + "|" + initials(""));
		Steps.print(some(["tea", "", "soup", "stew", "bread", "jam"]));
		Steps.print(some(["tea", "soup"]) + "|" + some([]));
		Steps.print(price(1905) + " " + price(5) + " " + price(-250));
		Steps.print(duration(45) + ", " + duration(60) + ", " + duration(125));
		Steps.print(alphabetical(["pear", "Apple", "fig", "apple"]));
		Steps.print(sentence(["tea"]) + "; " + sentence(["tea", "soup"]) + "; " + sentence(["tea", "soup", "jam"]) + "; " + sentence([]));
		final cards:Array<Card> = [
			{title: "Stew", minutes: 90, featured: false},
			{title: "Tea", minutes: 5, featured: true},
			{title: "Jam", minutes: 90, featured: true},
			{title: "Toast", minutes: 5, featured: false}
		];
		Steps.print(byTime(cards).map(card -> card.title).join(", "));
		Steps.print(featured(cards) + " " + featured([]));
		Steps.print(share(1, 3) + " " + share(2, 3) + " " + share(1, 0));
		Steps.print(pages(0, 10) + " " + pages(10, 10) + " " + pages(11, 10));
		Steps.print("" + columns("3") + columns("0") + columns("99") + columns("many"));
	}

	/** The first words of a text, up to `most` characters. **/
	static function excerpt(text:String, most:Int):String {
		final clean = text.trim();
		if (clean.length <= most) {
			return clean;
		}
		var kept = "";
		for (word in clean.split(" ")) {
			if (kept.length + word.length >= most) {
				break;
			}
			kept += (kept == "" ? "" : " ") + word;
		}
		return (kept == "" ? clean.substr(0, most) : kept) + "…";
	}

	static function slug(title:String):String {
		final letters = "abcdefghijklmnopqrstuvwxyz0123456789";
		var made = "";
		for (letter in title.trim().toLowerCase().split("")) {
			if (letters.contains(letter)) {
				made += letter;
			} else if (made != "" && !made.endsWith("-")) {
				made += "-";
			}
		}
		return made.endsWith("-") ? made.substr(0, -1) : made;
	}

	static function initials(name:String):String {
		return name.split(" ")
			.filter(part -> part != "")
			.map(part -> part.charAt(0).toUpperCase())
			.join("");
	}

	/** The first three names, and how many more there are. **/
	static function some(names:Array<String>):String {
		final filled = names.filter(name -> name != "");
		final more = filled.length - 3;
		return filled.slice(0, 3).join(", ") + (more > 0 ? ' and $more more' : "");
	}

	static function price(cents:Int):String {
		final whole = Std.int(cents / 100);
		final rest = Std.int(Math.max(cents, -cents)) % 100;
		return whole + "." + Std.string(rest).lpad("0", 2) + " €";
	}

	static function duration(minutes:Int):String {
		final hours = Math.floor(minutes / 60);
		final rest = minutes % 60;
		return if (hours == 0) '$rest min' else if (rest == 0) '$hours h' else '$hours h $rest min';
	}

	static function alphabetical(names:Array<String>):String {
		final sorted = names.copy();
		sorted.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return sorted.join(" ");
	}

	static function sentence(names:Array<String>):String {
		return switch (names.length) {
			case 0: "nothing";
			case 1: names[0];
			case _: names.slice(0, -1).join(", ") + " and " + names[names.length - 1];
		}
	}

	/** The quickest first, and those that take as long in the order they have. **/
	static function byTime(cards:Array<Card>):Array<Card> {
		final sorted = cards.copy();
		ArraySort.sort(sorted, (a, b) -> a.minutes - b.minutes);
		return sorted;
	}

	static function featured(cards:Array<Card>):String {
		final none:Card = {title: "Nothing", minutes: 0, featured: false};
		final first = cards.filter(card -> card.featured)[0] ?? none;
		return first.title;
	}

	static function share(part:Int, whole:Int):String {
		return whole > 0 ? Math.round(part * 100 / whole) + "%" : "none";
	}

	static function pages(posts:Int, each:Int):Int {
		return each > 0 ? Math.ceil(posts / each) : 0;
	}

	/** A number that a visitor gave, between 1 and 6. **/
	static function columns(given:String):Int {
		return Std.int(Math.max(1, Math.min(6, Std.parseInt(given) ?? 2)));
	}
}
