package negative;

import wordpresshx.WordPress;

/** wphx reads the description while it builds. */
final class AbilityDescriptionNotLiteral {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {
				ability: {
					name: "find-todo",
					label: "Find a todo",
					description: "Returns " + written
				}
			})
		]
	});

	static final written = "a todo.";
}
