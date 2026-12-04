package semantics;

typedef Title = {
	final title:String;
}

@:structInit final class Card {
	public final title = "Soup";
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({}));
	}
}

/** Haxe accepts a Card where a structure with its fields is expected; reflaxe.php passes a record class value only to its own class. **/
class Render {
	public static function card(card:Card):String {
		return Render.title(card);
	}

	public static function title(title:Title):String {
		return title.title;
	}
}
