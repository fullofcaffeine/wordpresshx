package negative;

import wordpresshx.WordPress;

/** wphx reads the name while it builds. */
final class AbilityNameNotLiteral {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {
				ability: {
					name: written,
					label: "Find a todo",
					description: "Returns the todo with this id."
				}
			})
		]
	});

	static final written = "find-todo";
}
