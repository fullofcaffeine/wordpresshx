package semantics;

typedef Card = {
	final title:String;
}

class Main {
	public static function main():Void {
		Sys.println(Render.titles(null));
	}
}

class Render {
	public static function titles(cards:Array<Card>):String {
		return cards == null ? "none" : "some";
	}
}
