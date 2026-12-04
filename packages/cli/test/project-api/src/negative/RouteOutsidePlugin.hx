package negative;

import wordpresshx.WordPress;

final class RouteOutsidePlugin {
	public static final definition = WordPress.plugin();
	public static final route = Rest.get("/todos/{id}", Public, NegativeTodos.show);
}
