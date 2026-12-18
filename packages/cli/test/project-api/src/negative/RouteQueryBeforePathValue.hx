package negative;

import wordpresshx.WordPress;

/** The path values come first, then the query values. */
final class RouteQueryBeforePathValue {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes/{id}", Public, find)]
	});

	public static function find(query:NegativeNote, id:Int):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}
