package semantics;

typedef Card = {
	final title:String;
	function label():String;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "Soup", label: () -> "soup"}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
