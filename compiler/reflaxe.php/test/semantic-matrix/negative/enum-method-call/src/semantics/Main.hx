package semantics;

enum abstract Status(String) {
	final Draft = "draft";
	final Published = "publish";

	public function label():String {
		return this == "draft" ? "Draft" : "Published";
	}
}

typedef Card = {
	final title:String;
	final status:Status;
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "Soup", status: Draft}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title + " " + card.status.label();
	}
}
