package negative;

import wordpresshx.WordPress;

final class RouteInvalidNamespace {
	public static final definition = WordPress.plugin({
		restNamespace: "Todo",
		routes: [Rest.get("/todos/{id}", Public, NegativeTodos.show)]
	});
}
