package semantics;

@:structInit final class Author {
	public final name = "Ana";
}

@:structInit final class Card {
	public final title = "Soup";
	public final author:Author;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({author: {}}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
