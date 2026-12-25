package negative;

import wordpresshx.WordPress;

/** WordPress registers only the first of two abilities with one name. */
final class AbilityNameTwice {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {
				ability: {
					name: "find-todo",
					label: "Find a todo",
					description: "Returns the todo with this id."
				}
			}),
			Rest.get("/jobs/{id}", UserCan(Read), NegativeTodos.show, {
				ability: {
					name: "find-todo",
					label: "Find a todo",
					description: "Returns the todo with this id."
				}
			})
		]
	});
}
