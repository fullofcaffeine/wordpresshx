package semantics;

/**
	An abstract with a member method. Haxe compiles the method to a static of
	the abstract's implementation class whose first parameter is named
	`this`, and PHP refuses to load a file with `$this` as a parameter. No
	admitted code can hold a value of this abstract to call the method on, so
	the build must stop at the method's declaration.
**/
abstract Name(String) from String {
	public static function greet(name:String):String {
		return "Hello, " + name;
	}

	public function shout(suffix:String):String {
		return this + suffix;
	}
}

class Main {
	public static function main():Void {
		Sys.println("abstract-member-method:stock-pass");
	}
}
