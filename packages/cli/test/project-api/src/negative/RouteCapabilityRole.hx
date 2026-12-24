package negative;

import wordpresshx.WordPress;

final class RouteCapabilityRole {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Capability.custom("editor")), NegativeTodos.show)
		]
	});
}
