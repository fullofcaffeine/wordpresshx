package negative;

import wordpresshx.WordPress;

/** WordPress calls the first route that matches, so /todos/latest after /todos/{name} never runs. */
final class RouteShadowed {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{name}", Public, byName),
			Rest.get("/todos/latest", Public, latest)
		]
	});

	public static function byName(name:String):NegativeTodo {
		return {id: name.length, title: name};
	}

	public static function latest():NegativeTodo {
		return {id: 1, title: "Latest"};
	}
}
