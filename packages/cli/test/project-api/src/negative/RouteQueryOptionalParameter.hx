package negative;

import wordpresshx.WordPress;

/** The generated PHP always passes the query values. */
final class RouteQueryOptionalParameter {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(?query:NegativeNote):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}
