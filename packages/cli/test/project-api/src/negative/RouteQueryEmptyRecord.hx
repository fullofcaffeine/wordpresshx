package negative;

import wordpresshx.WordPress;

/** A query record without fields reads nothing. */
final class RouteQueryEmptyRecord {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:{}):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}
