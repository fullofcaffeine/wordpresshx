package negative;

import wordpresshx.WordPress;

final class RouteCapabilityMisspelt {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Capability.custom("manage_option")), NegativeTodos.show)
		]
	});
}
