package negative;

import wordpresshx.WordPress;

/** WordPress registers no ability without a description. */
final class AbilityTextEmpty {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {
				ability: {
					name: "find-todo",
					label: "Find a todo",
					description: ""
				}
			})
		]
	});
}
