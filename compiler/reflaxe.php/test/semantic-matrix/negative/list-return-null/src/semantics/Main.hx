package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + label(names()));
	}

	static function label(names:Array<String>):String {
		return "names";
	}

	static function names():Array<String> {
		return null;
	}
}
