package semantics;

typedef Card = {
	final title:String;
	final tags:Array<String>;
}

class Main {
	public static function main():Void {
		Sys.println(Render.titles([{title: "Soup", tags: ["hot"]}]));
	}
}

class Render {
	public static function titles(cards:Array<Card>):String {
		return [for (card in cards) card.title].join(",");
	}
}
