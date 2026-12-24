package negative;

import wordpresshx.WordPress;

/** WordPress keeps these routes apart by their patterns, but the REST client would have one name for both. */
final class RouteNamedTwice {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id:\\d+}", Public, NegativeTodos.show),
			Rest.get("/todos/{id:[a-z-]+}", Public, bySlug)
		]
	});

	public static function bySlug(id:String):NegativeTodo {
		return {id: 1, title: id};
	}
}
