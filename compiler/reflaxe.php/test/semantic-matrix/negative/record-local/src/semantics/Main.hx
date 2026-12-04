package semantics;

typedef Card = {
	final title:String;
}

class Main {
	public static function main():Void {
		final card:Card = {title: "Soup"};
		Sys.println(Render.card(card));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
