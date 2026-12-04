package negative;

import wordpresshx.WordPress;

final class RouteCapabilityAlphabet {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Capability.custom("Edit Posts")), NegativeTodos.show)
		]
	});
}
