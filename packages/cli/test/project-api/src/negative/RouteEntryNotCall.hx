package negative;

import wordpresshx.WordPress;

/** A routes entry is one call that declares a route. */
final class RouteEntryNotCall {
	public static final definition = WordPress.plugin({
		routes: [NegativeTodos.show]
	});
}
