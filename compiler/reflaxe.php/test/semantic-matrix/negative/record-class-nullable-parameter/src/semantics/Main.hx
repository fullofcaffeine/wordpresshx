package semantics;

@:structInit final class Card {
	public final title = "Soup";
}

class Render {
	public static function card(card:Null<Card>):String {
		return "card";
	}
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({}));
	}
}
