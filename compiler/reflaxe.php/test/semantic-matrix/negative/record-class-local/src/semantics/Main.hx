package semantics;

@:structInit final class Card {
	public final title = "Soup";
}

class Main {
	public static function main():Void {
		final card:Card = {title: "Stew"};
		Sys.println(Render.card(card));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
