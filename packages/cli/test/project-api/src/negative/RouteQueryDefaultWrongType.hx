package negative;

import wordpresshx.WordPress;

/** A default has the type of its field. */
final class RouteQueryDefaultWrongType {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:Paging):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

typedef Paging = {
	@:default("1") final page:Int;
}
