package negative;

import wordpresshx.WordPress;

/** edit_user needs a user ID; without one WordPress checks edit_users, which the message names. */
final class RouteCapabilityPrimitive {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Capability.custom("edit_user")), NegativeTodos.show)
		]
	});
}
