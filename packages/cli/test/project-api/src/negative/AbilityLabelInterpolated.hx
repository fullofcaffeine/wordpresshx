package negative;

import wordpresshx.WordPress;

/** The value of `kind` would not reach the label. */
final class AbilityLabelInterpolated {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {
				ability: {
					name: "find-todo",
					label: 'Find a ${kind}',
					description: "Returns the todo with this id."
				}
			})
		]
	});

	static final kind = "todo";
}
