package negative;

import wordpresshx.WordPress;

final class RouteNamespaceWithoutRoutes {
	public static final definition = WordPress.plugin({
		restNamespace: "todo/v1"
	});
}
