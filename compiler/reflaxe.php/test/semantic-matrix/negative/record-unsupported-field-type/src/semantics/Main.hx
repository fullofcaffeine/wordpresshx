package semantics;

typedef Card = {
	final title:String;
	final ratio:Float;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "Soup", ratio: 0.5}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
