package semantics;

@:structInit final class Card {
	public final title:String;

	public function new(title:String) {
		this.title = title.toUpperCase();
	}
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
