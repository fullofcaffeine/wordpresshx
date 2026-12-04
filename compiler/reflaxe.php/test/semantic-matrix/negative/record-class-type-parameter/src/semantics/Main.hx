package semantics;

@:structInit final class Box<T> {
	public final title = "Soup";
}

typedef Card = Box<Int>;

class Main {
	public static function main():Void {
		Sys.println(Render.card({}));
	}
}

class Render {
	public static function card(card:Card):String {
		return card.title;
	}
}
