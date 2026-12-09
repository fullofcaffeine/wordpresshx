package semantics;

typedef Card = {
	final title:String;
}

class Render {
	public static function cards():Array<Card> {
		return [{title: "Soup"}];
	}
}

class Main {
	public static function main():Void {
		Sys.println(Std.string(Render.cards().length));
	}
}
