package negative;

import wordpresshx.WordPress;

/** Agents could call it without a permission check. */
final class PublicAbilityShown {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", Public, NegativeTodos.show, Ability({
				label: "Find a todo",
				description: "Returns one todo.",
				mcp: true
			}))
		]
	});
}
