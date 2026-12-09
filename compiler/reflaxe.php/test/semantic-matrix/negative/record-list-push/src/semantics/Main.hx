package semantics;

typedef Card = {
	final title:String;
}

class Main {
	public static function main():Void {
		Sys.println(Render.titles([{title: "Soup"}]));
	}
}

class Render {
	public static function titles(cards:Array<Card>):String {
		cards.push({title: "Tea"});
		return [for (card in cards) card.title].join(",");
	}
}
