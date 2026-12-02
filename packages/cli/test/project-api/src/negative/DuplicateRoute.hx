package negative;

import wordpresshx.WordPress;

final class DuplicateRoute {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<id>\\d+)",
				permission: Public,
				handler: NegativeTodos.show
			}),
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<id>\\d+)",
				permission: Capability("read"),
				handler: NegativeTodos.show
			})
		]
	});
}
