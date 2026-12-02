package negative;

import wordpresshx.WordPress;

final class RouteGroupMismatch {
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

	public static function show(todoId:Int):NegativeTodo {
		return {id: todoId, title: "Todo"};
	}
}
