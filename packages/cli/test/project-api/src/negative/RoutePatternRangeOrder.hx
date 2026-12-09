package negative;

import wordpresshx.WordPress;

/** PCRE refuses the range z-a, so preg_match would fail on every request. */
final class RoutePatternRangeOrder {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/tags/{name:[z-a]+}", Public, tag)]
	});

	public static function tag(name:String):{final name:String;} {
		return {name: name};
	}
}
