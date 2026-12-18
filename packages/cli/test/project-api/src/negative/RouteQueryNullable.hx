package negative;

import wordpresshx.WordPress;

/** The generated PHP always passes the query values, never null. */
final class RouteQueryNullable {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:Null<NegativeNote>):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}
