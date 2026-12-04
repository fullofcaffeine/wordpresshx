package negative;

import wordpresshx.WordPress;

/** A template names its values in braces; a raw PCRE group is not literal text. */
final class RouteNamedGroupSyntax {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/(?P<id>\\d+)", Public, NegativeTodos.show)]
	});
}
