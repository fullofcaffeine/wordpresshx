package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(2));
	}

	static function label(count:Int, ?limit:Int):String {
		return limit == null ? "any" : "some";
	}
}
