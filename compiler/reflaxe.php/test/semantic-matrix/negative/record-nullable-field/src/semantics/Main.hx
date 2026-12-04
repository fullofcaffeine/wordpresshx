package semantics;

typedef Card = {
	final title:String;
	final note:Null<String>;
}

/** Declared before Main, so reflaxe.php checks this declaration before the call. **/
class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "Soup", note: null}));
	}
}
