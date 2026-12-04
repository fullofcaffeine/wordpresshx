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

typedef Label = {
	final text:String;
}

enum abstract Shade(String) {
	final Light = "light";
	final Dark = "dark";
}

enum abstract Rank(Int) {
	final Low = 1;
	final High = 2;
}

/** A nested record, arrays of records and of enum abstracts, and an enum abstract field. */
typedef Board = {
	final title:String;
	final todos:Array<Todo>;
	final shades:Array<Shade>;
	final owner:{final name:String; final rank:Rank;};
}

final class Todos {
	public static function show(id:Int):Todo {
		return {id: id, title: "Todo " + id, done: id % 2 == 0};
	}

	public static function greet(times:Int, name:String):GreetingAlias {
		return {text: "Hello, " + name + "!", times: times};
	}

	/** Null answers 404. */
	public static function find(id:Int):Null<Todo> {
		return id > 10 ? null : show(id);
	}

	public static function label(label:String):Label {
		return {text: label};
	}

	public static function all():Array<Todo> {
		return [show(1), show(2)];
	}

	public static function board():Board {
		return {
			title: "Kitchen",
			todos: all(),
			shades: [Light, Dark],
			owner: {name: "Ada", rank: High}
		};
	}
}

/** An alias of a record is still a record. */
typedef GreetingAlias = Greeting;
