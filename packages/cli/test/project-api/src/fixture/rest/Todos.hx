package fixture.rest;

typedef Todo = {
	final id:Int;
	final title:String;
	final done:Bool;
}

typedef Greeting = {
	final text:String;
	final times:Int;
}

final class Todos {
	public static function show(id:Int):Todo {
		return {id: id, title: "Todo " + id, done: id % 2 == 0};
	}

	public static function greet(times:Int, name:String):GreetingAlias {
		return {text: "Hello, " + name + "!", times: times};
	}
}

/** An alias of a record is still a record. */
typedef GreetingAlias = Greeting;
