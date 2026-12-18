package negative;

import wordpresshx.WordPress;

/** A query string carries no exact Float. */
final class RouteQueryFloat {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/readings", Public, find)]
	});

	public static function find(query:Range):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

typedef Range = {
	final ?min:Float;
}
