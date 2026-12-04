package negative;

import wordpresshx.WordPress;

/** Compiled as the plugin oembed: the default namespace oembed/v1 is under WordPress's oembed vendor. */
final class RouteDefaultNamespaceOembed {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, NegativeTodos.show)]
	});
}
