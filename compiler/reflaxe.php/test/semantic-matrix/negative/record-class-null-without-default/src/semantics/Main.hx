package semantics;

@:structInit final class Card {
	public final title:String;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: null}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
