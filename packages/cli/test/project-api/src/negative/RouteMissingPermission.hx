package negative;

import wordpresshx.WordPress;

final class RouteMissingPermission {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", NegativeTodos.show)]
	});
}
