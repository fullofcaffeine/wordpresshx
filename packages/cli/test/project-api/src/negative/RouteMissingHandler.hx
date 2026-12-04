package negative;

import wordpresshx.WordPress;

final class RouteMissingHandler {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public)]
	});
}
