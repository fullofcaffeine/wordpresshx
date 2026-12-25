package negative;

import wordpresshx.WordPress;

/** The plugin's slug is not part of the written name. */
final class AbilityNameInvalid {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, Ability({
				label: "Find a todo",
				description: "Returns one todo.",
				name: "hook-tracer/find"
			}))
		]
	});
}
