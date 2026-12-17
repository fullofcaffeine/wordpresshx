package negative;

import wordpresshx.WordPress;

/** A GET request sends no JSON body. */
final class RouteBodyOnGet {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(body:NegativeNote):NegativeTodo {
		return {id: 1, title: body.text};
	}
}
