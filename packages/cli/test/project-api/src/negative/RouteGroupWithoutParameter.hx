package negative;

import wordpresshx.WordPress;

final class RouteGroupWithoutParameter {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<id>\\d+)/(?P<slug>[a-z-]+)",
				permission: Public,
				handler: NegativeTodos.show
			})
		]
	});
}
