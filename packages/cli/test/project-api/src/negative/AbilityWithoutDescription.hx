package negative;

import wordpresshx.WordPress;

/** An agent chooses an ability by its description. */
final class AbilityWithoutDescription {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {ability: {name: "find-todo", label: "Find a todo"}})
		]
	});
}
