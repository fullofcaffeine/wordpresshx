package negative;

import wordpresshx.WordPress;

/** PCRE refuses a {2,1} quantifier, whose minimum is above its maximum. */
final class RoutePatternQuantifierOrder {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/tags/{name:x{2,1}}", Public, tag)]
	});

	public static function tag(name:String):{final name:String;} {
		return {name: name};
	}
}
