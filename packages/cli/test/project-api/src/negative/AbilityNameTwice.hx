package negative;

import wordpresshx.WordPress;

/** The two paths give one name. */
final class AbilityNameTwice {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), NegativeTodos.show, Ability({label: "Find a todo", description: "Returns one todo."})),
			Rest.get("/todos-{id}", UserCan(Read), NegativeTodos.show, Ability({label: "Find a todo", description: "Returns one todo."}))
		]
	});
}
