package negative;

import wordpresshx.WordPress;

final class RouteInvalidNamespace {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "Todo",
				path: "/todos/(?P<id>\\d+)",
				permission: Public,
				handler: NegativeTodos.show
			})
		]
	});
}
