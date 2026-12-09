package semantics;

typedef Card = {
	final title:String;
}

class Main {
	public static function main():Void {
		Sys.println(Render.first([{title: "Soup"}]));
	}
}

class Render {
	public static function first(cards:Array<Card>):String {
		return cards[0].title;
	}
}
