package semantics;

@:structInit final class Card {
	public final title = "Soup";
	public final note:Null<String> = "x";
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
