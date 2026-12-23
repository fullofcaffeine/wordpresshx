package semantics;

class Main {
	public static function main():Void {
		Sys.println(card().title);
	}

	static function card() {
		return {title: "Soup"};
	}
}
