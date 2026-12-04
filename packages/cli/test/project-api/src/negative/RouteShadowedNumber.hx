package negative;

import wordpresshx.WordPress;

/** An Int value matches every all-digit segment. */
final class RouteShadowedNumber {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", Public, NegativeTodos.show),
			Rest.get("/todos/7", Public, seven)
		]
	});

	public static function seven():NegativeTodo {
		return {id: 7, title: "Seven"};
	}
}
