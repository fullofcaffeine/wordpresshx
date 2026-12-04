package semantics;

/** Tagged like the generated constructor, but its body changes the field: the literal would skip it. **/
@:structInit final class Card {
	public final title:String;

	@:compilerGenerated public function new(title:String) {
		this.title = title + "!";
	}
}

class Main {
	public static function main():Void {
		Sys.println(Render.card({title: "x"}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
