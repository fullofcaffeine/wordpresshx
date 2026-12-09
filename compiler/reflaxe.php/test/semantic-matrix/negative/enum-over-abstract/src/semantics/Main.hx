package semantics;

/** A plain abstract over String, as a brand type is. **/
abstract Markup(String) from String {}

/** Its values would be Markup values, so it is not closed. **/
enum abstract Badge(Markup) {
	final Star = "star";
}

typedef Card = {
	final title:String;
	final badge:Badge;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "Soup", badge: Star}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title + (card.badge == Star ? "*" : "");
	}
}
