package semantics;

typedef Card = {
	final title:String;
	final count:Int;
}

class Main {
	public static function main():Void {
		Sys.println(has([{title: "Tea", count: 1}]) ? "yes" : "no");
	}

	static function has(cards:Array<Card>):Bool {
		final tea:Card = {title: "Tea", count: 1};
		return cards.contains(tea);
	}
}
