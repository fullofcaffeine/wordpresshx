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
		Sys.println(Render.titles([{title: "Soup", author: {name: "Ann"}}]));
	}
}

class Render {
	public static function titles(cards:Array<Card>):String {
		return [for (card in cards) card.title].join(",");
	}
}
