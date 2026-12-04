package negative;

import wordpresshx.WordPress;

/** Two templates that differ only in the value's name match the same requests. */
final class DuplicateRouteRenamed {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", Public, NegativeTodos.show),
			Rest.get("/todos/{key}", Public, byKey)
		]
	});

	public static function byKey(key:Int):NegativeTodo {
		return {id: key, title: "Todo"};
	}
}
