package negative;

import wordpresshx.WordPress;

final class RouteNamedGroupSyntax {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?<id>\\d+)",
				permission: Public,
				handler: NegativeTodos.show
			})
		]
	});
}
