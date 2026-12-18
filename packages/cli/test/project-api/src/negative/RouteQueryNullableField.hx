package negative;

import wordpresshx.WordPress;

/** A query value that may be left out is written with ?. */
final class RouteQueryNullableField {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:Paging):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

typedef Paging = {
	final page:Null<Int>;
}
