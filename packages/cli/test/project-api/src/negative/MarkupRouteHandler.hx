package negative;

import wordpresshx.WordPress;

final class MarkupRouteHandler {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/status", Public, fixture.markup.Badge.respond)]
	});
}
