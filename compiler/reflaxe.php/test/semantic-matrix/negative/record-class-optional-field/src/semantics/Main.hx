package semantics;

@:structInit final class Card {
	public final title = "Soup";
	@:optional public final note:String;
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
