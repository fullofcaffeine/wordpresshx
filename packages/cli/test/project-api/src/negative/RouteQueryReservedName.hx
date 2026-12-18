package negative;

import wordpresshx.WordPress;

/** WordPress reads _fields from the query string itself. */
final class RouteQueryReservedName {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:Shown):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

typedef Shown = {
	final ?_fields:String;
}
