package negative;

import wordpresshx.WordPress;

final class RouteCapabilityNotLiteral {
	static final capability:Capability = EditPosts;
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", UserCan(capability), NegativeTodos.show)]
	});
}
