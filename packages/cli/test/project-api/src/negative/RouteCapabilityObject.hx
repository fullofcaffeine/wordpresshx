package negative;

import wordpresshx.WordPress;

/** edit_post needs a post ID, which a route's permission check does not pass. */
final class RouteCapabilityObject {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Capability.custom("edit_post")), NegativeTodos.show)
		]
	});
}
