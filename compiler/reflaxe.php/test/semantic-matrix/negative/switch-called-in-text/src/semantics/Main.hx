package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(2));
	}

	static function label(count:Int):String {
		return "<" + (switch (next(count)) {
			case 1: "one";
			case 2: "two";
			case _: "many";
		}) + ">";
	}

	static function next(count:Int):Int {
		return count + 1;
	}
}
