package negative;

import wordpresshx.WordPress;

/** The author chooses the name, which callers depend on. */
final class AbilityWithoutName {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {ability: {label: "Find a todo", description: "Returns the todo with this id."}})
		]
	});
}
