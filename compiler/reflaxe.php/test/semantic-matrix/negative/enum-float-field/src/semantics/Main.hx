package semantics;

typedef Card = {
	final title:String;
	final ratio:Ratio;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "Soup", ratio: Half}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
