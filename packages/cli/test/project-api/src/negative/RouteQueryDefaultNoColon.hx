package negative;

import wordpresshx.WordPress;

/** A default is written @:default; @default is metadata that WordPressHx does not read. */
final class RouteQueryDefaultNoColon {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:Paging):NegativeTodo {
		return {id: query.page, title: "Todo"};
	}
}

typedef Paging = {
	@default(1) final page:Int;
}
