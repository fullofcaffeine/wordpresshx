package negative;

import wordpresshx.WordPress;

final class RouteNullableParameter {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<id>\\d+)",
				permission: Public,
				handler: show
			})
		]
	});

	public static function show(id:Null<Int>):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}
