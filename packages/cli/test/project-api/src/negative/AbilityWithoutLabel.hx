package negative;

import wordpresshx.WordPress;

/** People see the label. */
final class AbilityWithoutLabel {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {ability: {name: "find-todo", description: "Returns the todo with this id."}})
		]
	});
}
