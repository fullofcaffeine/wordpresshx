package negative;

import wordpresshx.WordPress;

final class RouteHandlerCollision {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(Hooks.init, show)],
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<id>\\d+)",
				permission: Public,
				handler: NegativeTodos.show
			})
		]
	});

	public static function show():Void {}
}
