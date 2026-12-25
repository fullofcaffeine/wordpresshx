package negative;

import wordpresshx.WordPress;

/** Whether agents may call it must be readable in the route call. */
final class AbilityFlagNotLiteral {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, Ability({
				label: "Find a todo",
				description: "Returns one todo.",
				showInRest: open
			}))
		]
	});

	static final open = true;
}
