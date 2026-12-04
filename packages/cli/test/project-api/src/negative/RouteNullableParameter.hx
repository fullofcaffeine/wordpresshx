package negative;

import wordpresshx.WordPress;

final class RouteNullableParameter {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, show)]
	});

	public static function show(id:Null<Int>):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}
