package differential;

/** A recipe card: one record in place of three positional parameters. **/
typedef RecipeCard = {
	final dish:String;
	final minutes:Int;
	final vegetarian:Bool;
}

/**
	The same fields under another name, declared in another order. Haxe
	types records by their fields, so a RecipeCard is also a CardFields.
**/
typedef CardFields = {
	final vegetarian:Bool;
	final dish:String;
	final minutes:Int;
}

typedef Minutes = Int;
abstract Label(String) from String to String {}

/** Field types reached through a typedef and a plain abstract. **/
typedef Timer = {
	final label:Label;
	final minutes:Minutes;
}

typedef Dish = {
	final dish:String;
}

/** A record type that extends another with `>`; Haxe merges the fields. **/
typedef RankedDish = {
	> Dish,
	final rank:Int;
}

/** The same fields joined with `&`. **/
typedef JoinedDish = Dish & {
	final rank:Int;
}

/**
	Builds text from records the way a server template does: each function
	takes one typed record and reads its String, Int, and Bool fields.

	Trace prints when a value is computed, so the output also shows that
	PHP evaluates the values of an object literal in the order Haxe does.
**/
class Main {
	public static function main():Void {
		Sys.println(Cards.card({dish: "Soup", minutes: 20, vegetarian: true}));
		Sys.println(Cards.card({vegetarian: false, minutes: 95, dish: "Roast <beef> & 'jus' \"$x\" \\"}));
		Sys.println(Cards.card({dish: "é🚀 Crêpe", minutes: -1, vegetarian: false}));
		Sys.println(Cards.card({dish: "", minutes: 2147483647, vegetarian: true}));
		Sys.println(Cards.titled("Menu", {dish: "Tea", minutes: 3, vegetarian: true}, 2, ["hot", "quick"]));
		Sys.println(Cards.titled("Empty", {dish: "Water", minutes: 0, vegetarian: true}, -7, []));
		Sys.println(Cards.forwarded({dish: "Stew", minutes: 61, vegetarian: false}));
		Sys.println(Cards.pair({dish: "A", minutes: 1, vegetarian: true}, {dish: "B", minutes: 2, vegetarian: false}));
		Sys.println(Cards.tagged(["x", "y & z"], {dish: "Salad", minutes: 5, vegetarian: true}));
		Sys.println(Cards.tagged([], {dish: "Nothing", minutes: 0, vegetarian: false}));
		Sys.println(Cards.timer({label: Cards.label("Bake"), minutes: 45}));
		Sys.println(Cards.brief({minutes: 4, dish: "Toast"}));
		Sys.println(Cards.ranked({rank: 1, dish: "Soup"}));
		Sys.println(Cards.joined({dish: "Tea", rank: -2}));
		Sys.println(Cards.rebuilt({dish: "Pie", minutes: 2147483647, vegetarian: false}));
		Sys.println(Cards.computed("Rice", 3));
		Sys.println(Cards.computed("Beans", 4));
		Sys.println(Cards.card({minutes: Trace.count(7), vegetarian: Trace.flag(true), dish: Trace.mark("Ordered")}));
	}
}

class Cards {
	/** Reads every field: text, a number, a flag, and the text's length. **/
	public static function card(card:RecipeCard):String {
		return "<article><h2>" + (card.dish == "" ? "Untitled" : card.dish) + "</h2><p>" + Std.string(card.minutes) + " min, next "
			+ Std.string(card.minutes + 1) + (card.vegetarian ? ", vegetarian" : "") + ", " + Cards.speed(card) + ", " + Std.string(card.dish.length)
			+ " letters" + (card.dish < "M" ? ", early" : ", late") + "</p></article>";
	}

	/** Int ordering on a field. **/
	public static function speed(card:RecipeCard):String {
		return card.minutes > 60 ? "slow" : card.minutes < 0 ? "unknown" : card.vegetarian == true ? "quick and green" : "quick";
	}

	/** A record among String, Int, and Array<String> parameters. **/
	public static function titled(heading:String, card:RecipeCard, rank:Int, tags:Array<String>):String {
		return heading + " #" + Std.string(rank) + ": " + card.dish + " [" + tags.join(", ") + "]";
	}

	/** Passes the record on, also to a function whose record type has the same fields under another name. **/
	public static function forwarded(card:RecipeCard):String {
		return "forwarded " + Cards.card(card) + " / " + Cards.fields(card);
	}

	public static function fields(fields:CardFields):String {
		return fields.dish + (fields.vegetarian ? " (v)" : "") + " " + Std.string(fields.minutes);
	}

	/** Two record parameters. **/
	public static function pair(first:RecipeCard, second:RecipeCard):String {
		return first.dish
			+ "+"
			+ second.dish
			+ " = "
			+ Std.string(first.minutes + second.minutes)
			+ (first.vegetarian && !second.vegetarian ? " mixed" : "");
	}

	/** A comprehension's text reads the record's fields; the closure copies the record. **/
	public static function tagged(tags:Array<String>, card:RecipeCard):String {
		return "<ul>" + [
			for (tag in tags)
				"<li>" + card.dish + ": " + tag + (card.vegetarian ? " (v)" : "") + "</li>"
		].join("") + "</ul>";
	}

	/**
		A Label value for a Timer literal. Haxe wraps a String written
		directly in the literal in an unchecked conversion to Label, which
		reflaxe.php does not lower; a function declared to return Label
		needs no conversion.
	**/
	public static function label(name:String):Label {
		return name;
	}

	public static function timer(timer:Timer):String {
		return timer.label + " for " + Std.string(timer.minutes) + " min";
	}

	/** An anonymous record type written in place, without a typedef. **/
	/** A record extended with `>`, passed on where the same fields are joined with `&`. **/
	public static function ranked(dish:RankedDish):String {
		return "#" + Std.string(dish.rank) + " " + dish.dish + " / " + Cards.joined(dish);
	}

	public static function joined(dish:JoinedDish):String {
		return dish.dish + " ranked " + Std.string(dish.rank);
	}

	public static function brief(card:{final dish:String; final minutes:Int;}):String {
		return card.dish + " in " + Std.string(card.minutes);
	}

	/** Builds a new record from the fields of another. The Int addition wraps. **/
	public static function rebuilt(card:RecipeCard):String {
		return Cards.card({dish: card.dish + " again", minutes: card.minutes + 1, vegetarian: !card.vegetarian});
	}

	/** Builds a record from computed values. **/
	public static function computed(dish:String, minutes:Int):String {
		return Cards.card({dish: dish + "!", minutes: minutes * 2 + 1, vegetarian: minutes != 3});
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
