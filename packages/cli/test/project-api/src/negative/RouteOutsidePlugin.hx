package negative;

import wordpresshx.WordPress;

final class RouteOutsidePlugin {
	public static final definition = WordPress.plugin();
	public static final route = Rest.get({
		namespace: "todo/v1",
		path: "/todos/(?P<id>\\d+)",
		permission: Public,
		handler: NegativeTodos.show
	});
}
