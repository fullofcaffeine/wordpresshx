package negative;

import wordpresshx.WordPress;

final class RouteCapabilityNotLiteral {
	static final capability = "edit_posts";
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<id>\\d+)",
				permission: Capability(capability),
				handler: NegativeTodos.show
			})
		]
	});
}
