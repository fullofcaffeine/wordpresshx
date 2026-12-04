package negative;

import wordpresshx.WordPress;

/** The object form of earlier versions. */
final class RouteObjectForm {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				path: "/todos/{id}",
				permission: Public,
				handler: NegativeTodos.show
			})
		]
	});
}
