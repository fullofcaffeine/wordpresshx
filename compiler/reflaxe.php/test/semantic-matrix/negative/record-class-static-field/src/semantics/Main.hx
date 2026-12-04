package semantics;

@:structInit final class Card {
	public static final LIMIT = 3;

	public final title = "Soup";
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
