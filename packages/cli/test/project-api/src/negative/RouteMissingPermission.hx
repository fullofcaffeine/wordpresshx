package negative;

import wordpresshx.WordPress;

final class RouteMissingPermission {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({namespace: "todo/v1", path: "/todos/(?P<id>\\d+)", handler: NegativeTodos.show})
		]
	});
}
