package negative;

import wordpresshx.WordPress;

/** WordPress keeps one schema for a path value and a query value of one name. */
final class RouteQueryFieldNamedLikePath {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes/{id}", Public, find)]
	});

	public static function find(id:Int, query:Lookup):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

typedef Lookup = {
	final ?id:Int;
}
