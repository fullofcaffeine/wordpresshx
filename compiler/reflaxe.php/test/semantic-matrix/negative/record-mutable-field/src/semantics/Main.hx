package semantics;

typedef Card = {
	var title:String;
	final count:Int;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "Soup", count: 2}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
