package negative;

import wordpresshx.WordPress;

final class RouteVersionlessNamespace {
	public static final definition = WordPress.plugin({
		restNamespace: "recipes/latest",
		routes: [Rest.get("/todos/{id}", Public, NegativeTodos.show)]
	});
}
