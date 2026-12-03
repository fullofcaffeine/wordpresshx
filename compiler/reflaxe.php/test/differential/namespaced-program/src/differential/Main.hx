package differential;

/**
	A program compiled into a PHP namespace (see `defines`).

	Every generated class is declared in that namespace, so each call, `new`,
	and runtime helper call must name the class there: static calls between
	classes, a class renamed with `@:native`, an instance class, the Int
	runtime helper (runtime addition) and the String runtime helper (length),
	a closure, and a caught exception.
**/
@:native("app.Renamed")
class Renamed {
	public static function twice(value:Int):Int {
		return value + value;
	}
}

class Greeter {
	final prefix:String;

	public function new(prefix:String) {
		this.prefix = prefix;
	}

	public function greet(name:String):String {
		return this.prefix + name;
	}
}

class Labels {
	public static function bracket(text:String):String {
		return "[" + text + "]";
	}
}

class Main {
	public static function main():Void {
		if (Renamed.twice(21) == 42) {
			Sys.println("renamed static call:pass");
		} else {
			Sys.println("renamed static call:fail");
		}
		final greeter = new Greeter("instance call:");
		Sys.println(greeter.greet("pass"));
		Sys.println(Labels.bracket("static String call"));
		if ("A🚀".length == 2) {
			Sys.println("String runtime:pass");
		} else {
			Sys.println("String runtime:fail");
		}
		final suffix = ":pass";
		final mark = function(value:String):String {
			return value + suffix;
		};
		Sys.println(mark("closure"));
		try {
			throw new haxe.Exception("caught");
		} catch (error:haxe.Exception) {
			Sys.println(error.message + ":pass");
		}
	}
}
