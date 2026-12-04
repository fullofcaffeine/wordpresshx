package semantics;

interface Titled {}

@:structInit final class Card implements Titled {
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
