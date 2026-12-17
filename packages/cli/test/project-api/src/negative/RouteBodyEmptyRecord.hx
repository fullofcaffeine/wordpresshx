package negative;

import wordpresshx.WordPress;

/** A body record without fields carries nothing. */
final class RouteBodyEmptyRecord {
	public static final definition = WordPress.plugin({
		routes: [Rest.post("/pings", Public, ping)]
	});

	public static function ping(body:{}):NegativeTodo {
		return {id: 1, title: "Pong"};
	}
}
