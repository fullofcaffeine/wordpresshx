package fixture.wpslug;

typedef Todo = {
	final id:Int;
	final title:String;
}

final class Todos {
	public static function latest():Todo {
		return show(1);
	}

	public static function show(id:Int):Todo {
		return {id: id, title: "Todo " + id};
	}

	public static function code(code:String):Todo {
		return {id: code.length, title: code};
	}
}
