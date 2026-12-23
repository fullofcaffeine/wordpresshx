package semantics;

class Main {
	public static function main():Void {
		Sys.println(has() ? "yes" : "no");
	}

	static function has():Bool {
		return say("a,b").split(",").contains(say("b"));
	}

	static function say(value:String):String {
		Sys.println(value);
		return value;
	}
}
