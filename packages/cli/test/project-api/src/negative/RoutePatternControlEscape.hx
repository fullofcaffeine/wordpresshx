package negative;

import wordpresshx.WordPress;

/** PCRE reads \c( as one control character, so the value's group would end at the first ). */
final class RoutePatternControlEscape {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id:\\c(\\d+)(x\\c)}", Public, NegativeTodos.show)]
	});
}
