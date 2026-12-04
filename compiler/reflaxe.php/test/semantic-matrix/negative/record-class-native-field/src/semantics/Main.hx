package semantics;

@:structInit final class Card {
	@:native("heading") public final title = "Soup";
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
