package semantics;

@:structInit final class Card {
	public final title = Defaults.title();
}

class Defaults {
	public static function title():String {
		return "Soup";
	}
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
