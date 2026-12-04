package negative;

import wordpresshx.WordPress;

final class RouteCapabilityExist {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", UserCan(Capability.custom("exist")), NegativeTodos.show)]
	});
}
