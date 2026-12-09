package negative;

import wordpresshx.WordPress;

enum abstract Nothing(Int) {}

/** No value is one of the constants of an enum abstract without constants. */
final class RouteEnumWithoutConstants {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos", Public, all)]
	});

	public static function all():Array<Nothing> {
		return [];
	}
}
