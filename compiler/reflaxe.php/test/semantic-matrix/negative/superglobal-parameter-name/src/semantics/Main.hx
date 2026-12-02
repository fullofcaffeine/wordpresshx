package semantics;

class Main {
	static function echoText(_GET:String):String {
		return _GET;
	}

	public static function main():Void {
		Sys.println(echoText("a Haxe parameter named like a PHP superglobal"));
	}
}
