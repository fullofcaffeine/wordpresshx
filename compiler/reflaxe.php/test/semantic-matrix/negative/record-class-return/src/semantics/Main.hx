package semantics;

@:structInit final class Card {
	public final title = "Soup";
}

class Render {
	public static function make():Card {
		return {title: "Stew"};
	}

	public static function title(card:Card):String {
		return card.title;
	}
}

class Main {
	public static function main():Void {
		Sys.println(Render.title(Render.make()));
	}
}
