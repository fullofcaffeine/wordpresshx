package negative;

import wordpresshx.WordPress;

/** Compiled as the plugin wp: the default namespace wp/v1 is WordPress's own. */
final class RouteDefaultNamespaceWp {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, NegativeTodos.show)]
	});
}
