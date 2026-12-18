package negative;

import wordpresshx.WordPress;

/** A request has one query string, which query takes. */
final class RouteRecordBesideQuery {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:NegativeNote, filter:Filter):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

typedef Filter = {
	final ?page:Int;
}
