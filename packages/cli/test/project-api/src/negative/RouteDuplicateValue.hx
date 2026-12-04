package negative;

import wordpresshx.WordPress;

final class RouteDuplicateValue {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}/{id}", Public, NegativeTodos.show)]
	});
}
