package negative;

import wordpresshx.WordPress;

/** Only the parameter named query takes the query string. */
final class RouteRecordNotQuery {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(filter:NegativeNote):NegativeTodo {
		return {id: 1, title: filter.text};
	}
}
