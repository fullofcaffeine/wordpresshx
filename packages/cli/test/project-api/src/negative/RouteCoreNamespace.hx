package negative;

import wordpresshx.WordPress;

final class RouteCoreNamespace {
	public static final definition = WordPress.plugin({
		restNamespace: "wp-site-health/v1",
		routes: [Rest.get("/todos/{id}", Public, NegativeTodos.show)]
	});
}
