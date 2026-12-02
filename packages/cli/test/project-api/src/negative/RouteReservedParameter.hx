package negative;

import wordpresshx.WordPress;

final class RouteReservedParameter {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<request>\\d+)",
				permission: Public,
				handler: show
			})
		]
	});

	public static function show(request:Int):NegativeTodo {
		return {id: request, title: "Todo"};
	}
}
