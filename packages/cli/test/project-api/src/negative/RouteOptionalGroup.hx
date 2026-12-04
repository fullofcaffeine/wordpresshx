package negative;

import wordpresshx.WordPress;

/** A template cannot make a value optional: WordPress passes every value of the path. */
final class RouteOptionalGroup {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}?", Public, NegativeTodos.show)]
	});
}
