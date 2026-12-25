package negative;

import wordpresshx.WordPress;

/** A misspelled option. */
final class AbilityUnknownOption {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, Ability({
				label: "Find a todo",
				description: "Returns one todo.",
				showInrest: true
			}))
		]
	});
}
