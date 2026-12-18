package negative;

import wordpresshx.WordPress;

/** A field with a default is never null. */
final class RouteQueryDefaultOptional {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:Paging):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

typedef Paging = {
	@:default(1) final ?page:Int;
}
