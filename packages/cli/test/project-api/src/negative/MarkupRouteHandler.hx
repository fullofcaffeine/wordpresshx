package negative;

import wordpresshx.WordPress;

final class MarkupRouteHandler {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/status",
				permission: Permission.Public,
				handler: fixture.markup.Badge.respond
			})
		]
	});
}
