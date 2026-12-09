package negative;

import wordpresshx.WordPress;

/** edit_template is the meta capability of the wp_template post type: it needs a post ID. */
final class RouteCapabilityTemplate {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Capability.custom("edit_template")), NegativeTodos.show)
		]
	});
}
