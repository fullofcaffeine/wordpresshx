package semantics;

@:structInit final class Card {
	public final title = "Soup";
	public final count = 1;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({count: Values.count(2), title: Values.title("Stew")}));
	}
}

/** Haxe evaluates count before title, as written; a PHP array literal in field order would not. **/
class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}

class Values {
	public static function count(value:Int):Int {
		Sys.println("count");
		return value;
	}

	public static function title(value:String):String {
		Sys.println("title");
		return value;
	}
}
