package negative;

import wordpresshx.WordPress;

/** So must the ability. */
final class AbilityNotObject {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {ability: shared})]
	});

	static final shared:AbilityOptions = {name: "find-todo", label: "Find a todo", description: "Returns the todo with this id."};
}
