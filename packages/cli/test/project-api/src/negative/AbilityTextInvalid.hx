package negative;

import wordpresshx.WordPress;

/** Translation tools read `% d` as a placeholder. */
final class AbilityTextInvalid {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {
				ability: {
					name: "find-todo",
					label: "100% done",
					description: "Returns the todo with this id."
				}
			})
		]
	});
}
