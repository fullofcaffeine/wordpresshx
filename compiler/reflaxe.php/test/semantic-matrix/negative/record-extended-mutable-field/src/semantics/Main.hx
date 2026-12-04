package semantics;

typedef Base = {
	var title:String;
}

/** Extending a structure does not make its fields final. **/
typedef Card = {
	> Base,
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
