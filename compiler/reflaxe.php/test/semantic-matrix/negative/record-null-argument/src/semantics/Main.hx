package semantics;

typedef Card = {
	final title:String;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card(null) + "!");
	}
}

class Render {
	public static function card(card:Card):String {
		return "card";
	}
}
