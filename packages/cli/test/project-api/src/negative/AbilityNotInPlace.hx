package negative;

import wordpresshx.WordPress;

/** The options of an ability must be written in the route call. */
final class AbilityNotInPlace {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, Ability(shared))]
	});

	static final shared:AbilityOptions = {label: "Find a todo", description: "Returns one todo."};
}
