package negative;

import wordpresshx.WordPress;

/** Lists are not query values. */
final class RouteQueryArray {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:Picked):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

typedef Picked = {
	final ids:Array<Int>;
}
