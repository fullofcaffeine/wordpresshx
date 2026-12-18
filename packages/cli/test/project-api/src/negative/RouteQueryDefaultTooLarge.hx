package negative;

import wordpresshx.WordPress;

/** An Int default is within the 32-bit range. */
final class RouteQueryDefaultTooLarge {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:Defaults):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

typedef Defaults = {
	@:default(2147483648) final page:Int;
}
