package semantics;

typedef Author = {
	final name:String;
}

typedef Card = {
	final title:String;
	final author:Author;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "Soup", author: {name: "Ana"}}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
