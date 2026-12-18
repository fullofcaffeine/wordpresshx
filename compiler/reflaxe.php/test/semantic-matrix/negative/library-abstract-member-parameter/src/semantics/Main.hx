package semantics;

class Main {
	public static function main():Void {
		Sys.println("library-abstract-member-parameter:stock-pass");
	}
}

/** Compiled although nothing calls it: every method of a source-owned class is. */
class Render {
	public static function content(content:Html):String {
		return "content";
	}
}
