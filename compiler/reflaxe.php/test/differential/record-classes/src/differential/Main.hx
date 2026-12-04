package differential;

typedef Minutes = Int;
abstract Label(String) from String to String {}

/**
	A record class: a final `@:structInit` class whose fields are public,
	final, and String, Int, or Bool. Each initializer is the default that a
	literal leaving the field out gets; `servings` has none, so every
	literal gives it.
**/
@:structInit final class RecipeCard {
	public final dish = "Untitled \"dish\" $x \\ é🚀";
	public final minutes:Minutes = 15;
	public final offset = -3;
	public final vegetarian = true;
	public final servings:Int;
}

/**
	A second record class. A field of a plain abstract type has no
	initializer: Haxe types a literal String there as a conversion, which
	is not a constant.
**/
@:structInit final class Badge {
	public final label:Label;
	public final rank = 0;
}

/**
	A @:structInit class that breaks the record class rules (it is not
	final and declares its own constructor) and no method takes as a
	parameter: it stays an ordinary class with a private String field and a
	String method, compiled as it was before record classes.
**/
@:structInit class Greeter {
	final greeting:String;

	public function new(greeting:String) {
		this.greeting = greeting;
	}

	public function greet(name:String):String {
		return greeting + ", " + name;
	}
}

typedef Note = {
	final text:String;
}

/**
	Builds text from record class values the way a server template does.
	Main is compiled too, so its literals are lowered as well: omitted
	fields take their initializers, and an explicit null does the same,
	because the generated constructor replaces a null argument with the
	initializer.
**/
class Main {
	public static function main():Void {
		Sys.println(Cards.card({servings: 2}));
		Sys.println(Cards.card({
			dish: "Soup",
			minutes: 20,
			offset: 0,
			vegetarian: false,
			servings: 4
		}));
		Sys.println(Cards.card({vegetarian: false, servings: 1, dish: "Roast <beef> & 'jus'"}));
		Sys.println(Cards.card({dish: null, servings: 3}));
		Sys.println(Cards.card({dish: "", minutes: 2147483647, servings: -1}));
		Sys.println(Cards.forwarded({dish: "Stew", servings: 6}));
		Sys.println(Cards.pair({dish: "A", servings: 1}, {dish: "B", minutes: 2, servings: 2}));
		Sys.println(Cards.mixed("Menu", {servings: 2}, 7, ["hot", "quick"], {text: "today"}, {label: Cards.label("new"), rank: 1}));
		Sys.println(Cards.tagged(["x", "y & z"], {dish: "Salad", servings: 1}));
		Sys.println(Cards.tagged([], {servings: 0}));
		Sys.println(Cards.badge({label: Cards.label("best"), rank: -2}));
		Sys.println(Cards.badge({label: Cards.label("plain")}));
		Sys.println(Cards.computed("Rice", 3));
		final greeter = new Greeter("Hello");
		Sys.println(greeter.greet("Ana"));
		Sys.println(Cards.card({
			dish: Trace.mark("Ordered"),
			minutes: Trace.count(7),
			vegetarian: Trace.flag(false),
			servings: Trace.count(2)
		}));
	}
}

class Cards {
	/** Reads every field: text, numbers, a flag, and the text's length. **/
	public static function card(card:RecipeCard):String {
		return "<article><h2>" + (card.dish == "" ? "Untitled" : card.dish) + "</h2><p>" + Std.string(card.minutes) + " min, offset "
			+ Std.string(card.offset) + ", next " + Std.string(card.minutes + 1) + (card.vegetarian ? ", vegetarian" : "") + ", serves "
			+ Std.string(card.servings) + ", " + Cards.speed(card) + ", " + Std.string(card.dish.length) + " letters"
			+ (card.dish < "M" ? ", early" : ", late") + "</p></article>";
	}

	/** Int ordering and Bool equality on fields. **/
	public static function speed(card:RecipeCard):String {
		return card.minutes > 60 ? "slow" : card.minutes < 0 ? "unknown" : card.vegetarian == true ? "quick and green" : "quick";
	}

	/** Passes the value on to a function of the same class. **/
	public static function forwarded(card:RecipeCard):String {
		return "forwarded " + Cards.card(card) + " / " + Cards.speed(card);
	}

	/** Two record class parameters. **/
	public static function pair(first:RecipeCard, second:RecipeCard):String {
		return first.dish
			+ "+"
			+ second.dish
			+ " = "
			+ Std.string(first.minutes + second.minutes)
			+ (first.vegetarian && !second.vegetarian ? " mixed" : "");
	}

	/** A record class among String, Int, Array<String>, structure, and another record class parameter. **/
	public static function mixed(heading:String, card:RecipeCard, rank:Int, tags:Array<String>, note:Note, badge:Badge):String {
		return heading
			+ " #"
			+ Std.string(rank)
			+ ": "
			+ card.dish
			+ " ["
			+ tags.join(", ")
			+ "] "
			+ note.text
			+ " "
			+ Cards.badge(badge);
	}

	/** A comprehension's text reads the value's fields. **/
	public static function tagged(tags:Array<String>, card:RecipeCard):String {
		return "<ul>" + [
			for (tag in tags)
				"<li>" + card.dish + ": " + tag + (card.vegetarian ? " (v)" : "") + "</li>"
		].join("") + "</ul>";
	}

	public static function label(name:String):Label {
		return name;
	}

	public static function badge(badge:Badge):String {
		return badge.label + " #" + Std.string(badge.rank);
	}

	/** Builds a value from computed fields, leaving the others at their defaults. **/
	public static function computed(dish:String, servings:Int):String {
		return Cards.card({dish: dish + "!", servings: servings * 2 + 1, vegetarian: servings != 3});
	}
}

class Trace {
	public static function mark(label:String):String {
		Sys.println("mark " + label);
		return label;
	}

	public static function count(value:Int):Int {
		Sys.println("count " + Std.string(value));
		return value;
	}

	public static function flag(value:Bool):Bool {
		Sys.println(value ? "flag true" : "flag false");
		return value;
	}
}
