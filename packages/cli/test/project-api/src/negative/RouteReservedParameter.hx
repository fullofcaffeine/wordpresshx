package negative;

import wordpresshx.WordPress;

final class RouteReservedParameter {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{request}", Public, show)]
	});

	public static function show(request:Int):NegativeTodo {
		return {id: request, title: "Todo"};
	}
}
