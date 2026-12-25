package negative;

import wordpresshx.WordPress;

/** A misspelled option of the ability. */
final class AbilityUnknownOption {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {
				ability: {
					name: "find-todo",
					label: "Find a todo",
					description: "Returns the todo with this id.",
					showInrest: true
				}
			})
		]
	});
}
