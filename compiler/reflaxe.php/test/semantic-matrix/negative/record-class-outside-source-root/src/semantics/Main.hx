package semantics;

class Main {
	public static function main():Void {
		Sys.println(Render.card({}));
	}
}

class Render {
	public static function card(card:LibCard):String {
		return card.title;
	}
}
