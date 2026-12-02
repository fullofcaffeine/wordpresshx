package semantics;

class Main {
	public static function main():Void {
		Sys.println(Render.labelled(["a"], "x"));
	}
}

class Render {
	public static function labelled(values:Array<String>, mark:String):String {
		final card = new Card(mark);
		return [for (value in values) value + card.label()].join("");
	}
}

class Card {
	final title:String;

	public function new(title:String) {
		this.title = title;
	}

	public function label():String {
		return title;
	}
}
