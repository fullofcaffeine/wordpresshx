package semantics;

@:structInit final class Card {
	public var title = "Soup";
	public final count = 2;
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
