package differential;

/**
	Classes and members renamed with `@:native`.

	Haxe applies `@:native` after typing, so the compiler sees each name twice:
	the Haxe name while it checks and lowers the program, and the native name
	when Reflaxe asks it to emit. Every declaration and every call site must use
	the same PHP name. The renamed members take parameters so that Haxe's own
	constant folding cannot change their bodies.
**/
@:native("RenamedArithmetic")
class Arithmetic {
	public static function twice(value:Int):Int {
		return value + value;
	}

	@:native("tripleRenamed")
	public static function triple(value:Int):Int {
		return value * 3;
	}
}

@:native("app.RenamedGreeter")
class Greeter {
	@:native("prefixRenamed")
	final prefix:String;

	public function new(prefix:String) {
		this.prefix = prefix;
	}

	@:native("greetRenamed")
	public function greet(name:String):String {
		return this.prefix + name;
	}

	public function shout(name:String):String {
		return greet(name) + "!";
	}
}

class Main {
	@:native("suffixRenamed")
	static function suffix(text:String):String {
		return text + " (renamed)";
	}

	static function sum(first:Int, second:Int):Int {
		return Arithmetic.twice(first) + Arithmetic.triple(second);
	}

	public static function main():Void {
		if (sum(2, 5) == 19) {
			Sys.println("twice(2) + triple(5) == 19");
		} else {
			Sys.println("twice(2) + triple(5) != 19");
		}
		final greeter = new Greeter("hello ");
		Sys.println(greeter.greet("native"));
		Sys.println(greeter.shout("again"));
		Sys.println(suffix("static"));
	}
}
