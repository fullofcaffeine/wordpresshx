package semantics;

class Greeter {
	final greeting:String;

	public function new(greeting:String = "Hello ") {
		this.greeting = greeting;
	}

	public function greet(name:String):String {
		return greeting + name;
	}
}

class Main {
	public static function main():Void {
		Sys.println(new Greeter().greet("reader"));
	}
}
