package negative;

import wordpresshx.WordPress;

/** A GET route only reads. */
final class ReadAbilityDestructive {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, Ability({
				label: "Find a todo",
				description: "Returns one todo.",
				destructive: true
			}))
		]
	});
}
