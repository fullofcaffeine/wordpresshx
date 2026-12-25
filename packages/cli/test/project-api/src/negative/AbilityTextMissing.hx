package negative;

import wordpresshx.WordPress;

/** An agent chooses an ability by its description too. */
final class AbilityTextMissing {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, Ability({label: "Find a todo"}))
		]
	});
}
