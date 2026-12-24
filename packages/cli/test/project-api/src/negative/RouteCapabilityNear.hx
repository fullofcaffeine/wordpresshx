package negative;

import wordpresshx.WordPress;

final class RouteCapabilityNear {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Capability.custom("edit_hosts")), NegativeTodos.show)
		]
	});
}
