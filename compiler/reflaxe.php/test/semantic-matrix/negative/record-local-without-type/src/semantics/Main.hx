package semantics;

class Main {
	public static function main():Void {
		Sys.println(text());
	}

	/** The fields of a literal without a declared type can change. */
	static function text():String {
		final card = {title: "Soup"};
		final same = card;
		card.title = "Tea";
		return same.title;
	}
}
