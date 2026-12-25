package negative;

import wordpresshx.WordPress;

/** The options of a route must be written in the call. */
final class AbilityOptionsNotObject {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, shared)]
	});

	static final shared:RouteOptions = {};
}
