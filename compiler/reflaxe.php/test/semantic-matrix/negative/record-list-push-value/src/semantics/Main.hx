package semantics;

typedef Card = {
	final title:String;
}

class Main {
	public static function main():Void {
		Sys.println(Render.titles([{title: "Soup"}]));
	}
}

class Render {
	public static function titles(cards:Array<Card>):String {
		return Std.string(cards.push({title: "Tea"}));
	}
}
