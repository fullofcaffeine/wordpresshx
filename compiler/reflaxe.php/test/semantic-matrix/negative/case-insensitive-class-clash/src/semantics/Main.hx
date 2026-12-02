package semantics;

class Main {
	public static function main():Void {
		Sys.println(Greeter.greet("a"));
		Sys.println(GREETER.greet("b"));
	}
}

class Greeter {
	public static function greet(name:String):String {
		return "hello " + name;
	}
}

class GREETER {
	public static function greet(name:String):String {
		return "HELLO " + name;
	}
}
