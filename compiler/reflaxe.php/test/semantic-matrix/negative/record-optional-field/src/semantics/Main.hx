package semantics;

typedef Card = {
	final title:String;
	@:optional final note:String;
}

/** Declared before Main, so reflaxe.php checks this declaration before the call. **/
class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "Soup"}));
	}
}
