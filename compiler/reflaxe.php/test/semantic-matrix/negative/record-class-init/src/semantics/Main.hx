package semantics;

class Main {
	public static function main():Void {
		final card:Card = {name: "card"};
		Sys.println(card.name);
	}
}

@:structInit final class Card {
	public final name:String;

	static function __init__():Void {
		Sys.println("first");
	}
}
