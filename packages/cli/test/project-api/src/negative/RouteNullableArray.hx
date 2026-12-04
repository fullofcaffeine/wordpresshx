package negative;

import wordpresshx.WordPress;

/** An array answers [] when it is empty; only a record may be null. */
final class RouteNullableArray {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos", Public, all)]
	});

	public static function all():Null<Array<NegativeTodo>> {
		return null;
	}
}
