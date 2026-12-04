package semantics;

typedef Title = {
	final title:String;
}

typedef Card = {
	final title:String;
	final count:Int;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "Soup", count: 2}));
	}
}

/** Haxe accepts a Card where a Title is expected; the PHP array would carry a key the PHPDoc shape does not name. **/
class Render {
	public static function card(card:Card):String {
		return Render.title(card);
	}

	public static function title(title:Title):String {
		return title.title;
	}
}
