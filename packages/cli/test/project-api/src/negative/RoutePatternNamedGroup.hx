package negative;

import wordpresshx.WordPress;

final class RoutePatternNamedGroup {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id:(?P<digits>\\d+)}", Public, NegativeTodos.show)]
	});
}
