package semantics;

typedef Entry = {
	final title:String;
	final content:Html;
}

class Main {
	public static function main():Void {
		Sys.println("library-abstract-member-record-field:stock-pass");
	}
}

/** Compiled although nothing calls it: every method of a source-owned class is. */
class Render {
	public static function entry(entry:Entry):String {
		return entry.title;
	}
}
