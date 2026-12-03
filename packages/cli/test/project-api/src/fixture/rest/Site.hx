package fixture.rest;

import wordpresshx.WordPress;

/** Positive tracer: two REST routes and one hook, in a fixed registration order. */
final class Site {
	public static final definition = WordPress.plugin({
		updateUri: "https://updates.example.com/hook-tracer/",
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<id>\\d+)",
				permission: Permission.Capability("edit_posts"),
				handler: Todos.show
			}),
			Rest.get({
				namespace: "todo/v1",
				path: "/greetings/(?P<name>[\\w-]+)/(?P<times>\\d+)",
				permission: Public,
				handler: Todos.greet
			})
		],
		hooks: [Hook.action(Hooks.restApiInit, onRestApiInit)]
	});

	public static function onRestApiInit():Void {}
}
