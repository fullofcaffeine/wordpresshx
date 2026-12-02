package negative;

import wordpresshx.WordPress;

final class RouteCapabilityAlphabet {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<id>\\d+)",
				permission: Capability("Edit Posts"),
				handler: NegativeTodos.show
			})
		]
	});
}
