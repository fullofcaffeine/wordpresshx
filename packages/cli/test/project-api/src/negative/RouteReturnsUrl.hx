package negative;

import wordpress.hx.output.ValidatedUrl;
import wordpresshx.WordPress;

/** Nothing checks a route's answer as a link, so the type would promise what nobody did. */
final class RouteReturnsUrl {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/home", Public, home)]
	});

	public static function home():{final url:ValidatedUrl;} {
		return {url: "/"};
	}
}
