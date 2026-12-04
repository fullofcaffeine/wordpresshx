package negative;

import wordpresshx.WordPress;

final class RouteUnknownPathValue {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}/{slug}", Public, NegativeTodos.show)]
	});
}
