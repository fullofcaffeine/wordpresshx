package semantics;

enum abstract Status(String) {
	final Draft = "draft";
}

@:structInit final class Card {
	public final title:String = "";
	public final status:Status = Draft;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "Soup"}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
