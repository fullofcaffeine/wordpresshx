package negative;

import wordpresshx.WordPress;

final class RouteCustomCapabilityNotLiteral {
	static final name = "manage_todos";
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", UserCan(Capability.custom(name)), NegativeTodos.show)]
	});
}
