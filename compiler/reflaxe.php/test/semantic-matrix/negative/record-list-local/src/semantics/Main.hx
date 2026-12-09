package semantics;

typedef Card = {
	final title:String;
}

class Main {
	public static function main():Void {
		final cards:Array<Card> = [{title: "Soup"}];
		Sys.println(Render.titles(cards));
	}
}

class Render {
	public static function titles(cards:Array<Card>):String {
		return [for (card in cards) card.title].join(",");
	}
}
