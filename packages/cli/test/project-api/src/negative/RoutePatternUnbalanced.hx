package negative;

import wordpresshx.WordPress;

/** A value's pattern must not close the value's group early. */
final class RoutePatternUnbalanced {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id:\\d+)(x}", Public, NegativeTodos.show)]
	});
}
