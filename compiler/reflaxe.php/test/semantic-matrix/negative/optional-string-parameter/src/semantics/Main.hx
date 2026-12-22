package semantics;

/** The error is at the parameter, not at the call, which the compiler reaches first. **/
class Main {
	public static function main():Void {
		Sys.println(Text.label(3, "a"));
	}
}

class Text {
	public static function label(count:Int, // the note is optional
		text:String, ?note:String):String {
		return note == null ? text + count : text;
	}
}
