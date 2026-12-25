package negative;

import wordpresshx.WordPress;

/** PHP method names ignore case. */
final class AbilityRegisterCollision {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), Register_Abilities, {
				ability: {
					name: "find-todo",
					label: "Find a todo",
					description: "Returns the todo with this id."
				}
			})
		]
	});

	public static function Register_Abilities(id:Int):NegativeTodo {
		return {id: id, title: "Todo"};
	}
}
