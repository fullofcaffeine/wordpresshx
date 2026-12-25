package negative;

import wordpresshx.WordPress;

/** Agents could call it without a permission check. */
final class PublicAbilityInRest {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", Public, NegativeTodos.show, {
				ability: {
					name: "find-todo",
					label: "Find a todo",
					description: "Returns the todo with this id.",
					showInRest: true
				}
			})
		]
	});
}
