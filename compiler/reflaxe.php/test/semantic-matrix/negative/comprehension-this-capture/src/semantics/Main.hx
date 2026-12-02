package semantics;

class Main {
	public static function main():Void {
		Sys.println(new Card("T").render("x"));
	}
}

class Card {
	final title:String;

	public function new(title:String) {
		this.title = title;
	}

	/** Haxe would unroll the loop over the literal; the build turns that off, so it stays a comprehension. **/
	public function render(extra:String):String {
		return [for (value in [extra, extra]) value + title].join("");
	}
}
