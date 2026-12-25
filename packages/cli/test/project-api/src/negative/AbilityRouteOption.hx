package negative;

import wordpresshx.WordPress;

/** A misspelled option of the route. */
final class AbilityRouteOption {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {abilty: {name: "find-todo"}})
		]
	});
}
