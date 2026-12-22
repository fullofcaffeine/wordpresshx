package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(3));
	}

	static function label(count:Int):String {
		var note:Null<String>;
		if (count > 2) {
			note = "many";
		} else {
			note = null;
		}
		return note == null ? "none" : "some";
	}
}
