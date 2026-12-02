package differential;

/**
	Static methods of an abstract.

	`Greeting` declares static methods only, so it is not a plain abstract and
	keeps its own type, but its implementation class has no member methods.
	Each static method lowers like a static method of a class. (A member
	method would take the abstract's value as a parameter named `this`;
	reflaxe.php rejects those, see the negative fixture
	abstract-member-method.)
**/
abstract Greeting(String) {
	public static function hello(name:String):String {
		return "Hello, " + name;
	}

	public static function sortsBefore(name:String, other:String):Bool {
		return name < other;
	}
}

class Main {
	public static function main():Void {
		Sys.println(Greeting.hello("Ada"));
		if (Greeting.sortsBefore("Ada", "Cy")) {
			Sys.println("Ada sorts before Cy");
		} else {
			Sys.println("Ada does not sort before Cy");
		}
	}
}
