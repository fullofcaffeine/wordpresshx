package semantics;

abstract Link(String) {}

typedef Card = {
	final title:String;
	final link:Null<Link>;
}

/** A Link is a valid field. It is the null case that the record cannot carry. **/
class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "Soup", link: null}));
	}
}
