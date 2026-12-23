package semantics;

class Main {
	public static function main():Void {
		Other.go();
	}

	public static function say(text:String):Void {
		Sys.println(text);
	}
}

class Other {
	static function __init__():Void {
		Main.say("first");
	}

	public static function go():Void {
		Main.say("second");
	}
}
