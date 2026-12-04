package semantics;

class Base {}

@:structInit final class Card extends Base {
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
