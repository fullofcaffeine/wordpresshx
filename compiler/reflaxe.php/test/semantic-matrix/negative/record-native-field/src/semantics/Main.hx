package semantics;

typedef Card = {
	@:native("heading") final title:String;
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
