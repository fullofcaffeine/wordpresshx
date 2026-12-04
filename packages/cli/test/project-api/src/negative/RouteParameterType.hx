package negative;

import wordpresshx.WordPress;

final class RouteParameterType {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, show)]
	});

	public static function show(id:Float):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}
