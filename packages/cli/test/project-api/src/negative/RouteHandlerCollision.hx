package negative;

import wordpresshx.WordPress;

final class RouteHandlerCollision {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(Hooks.init, show)],
		routes: [Rest.get("/todos/{id}", Public, NegativeTodos.show)]
	});

	public static function show():Void {}
}
