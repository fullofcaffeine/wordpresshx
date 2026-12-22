package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(2));
	}

	static function label(count:Int):String {
		return isMany(count) ? "many" : "one";
	}

	static function isMany(count:Int):Bool {
		return count > 1;
	}
}
