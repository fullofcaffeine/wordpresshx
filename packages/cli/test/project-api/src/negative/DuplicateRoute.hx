package negative;

import wordpresshx.WordPress;

final class DuplicateRoute {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", Public, NegativeTodos.show),
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show)
		]
	});
}
