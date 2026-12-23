package semantics;

class Main {
	public static function main():Void {
		Sys.println(text(["a"]));
	}

	static function text(given:Array<String>):String {
		var names = given;
		if (names.length > 0) {
			names = ["b"].concat(given);
			return names[0];
		}
		return "";
	}
}
