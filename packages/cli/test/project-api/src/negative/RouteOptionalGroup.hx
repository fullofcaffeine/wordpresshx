package negative;

import wordpresshx.WordPress;

final class RouteOptionalGroup {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos(?:/(?P<id>\\d+))?",
				permission: Public,
				handler: NegativeTodos.show
			})
		]
	});
}
