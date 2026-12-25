package negative;

import wordpresshx.WordPress;

/** The fix gives the words of the written name. */
final class AbilityNameCapitals {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {
				ability: {
					name: "findTodo_byId",
					label: "Find a todo",
					description: "Returns the todo with this id."
				}
			})
		]
	});
}
