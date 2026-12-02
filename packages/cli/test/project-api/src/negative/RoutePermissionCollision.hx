package negative;

import wordpresshx.WordPress;

final class RoutePermissionCollision {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<id>\\d+)",
				permission: Capability("read"),
				handler: can_read
			})
		]
	});

	public static function can_read(id:Int):NegativeTodo {
		return {id: id, title: "Todo"};
	}
}
