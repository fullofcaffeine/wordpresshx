package negative;

import wordpresshx.WordPress;

final class RouteParameterNotInPath {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos", Public, show)]
	});

	public static function show(todoId:Int):NegativeTodo {
		return {id: todoId, title: "Todo"};
	}
}
