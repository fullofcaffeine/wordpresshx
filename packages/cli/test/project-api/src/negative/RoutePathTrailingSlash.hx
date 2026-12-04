package negative;

import wordpresshx.WordPress;

final class RoutePathTrailingSlash {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}/", Public, NegativeTodos.show)]
	});
}
