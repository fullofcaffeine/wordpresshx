package negative;

import wordpresshx.WordPress;

/** The plugin's slug is not part of the written name. */
final class AbilityNameInvalid {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, {
				ability: {
					name: "hook-tracer/find",
					label: "Find a todo",
					description: "Returns the todo with this id."
				}
			})
		]
	});
}
