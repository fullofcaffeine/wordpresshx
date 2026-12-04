package negative;

import wordpresshx.WordPress;

final class RouteCoreNamespace {
	public static final definition = WordPress.plugin({
		restNamespace: "wp/v2",
		routes: [Rest.get("/todos/{id}", Public, NegativeTodos.show)]
	});
}
