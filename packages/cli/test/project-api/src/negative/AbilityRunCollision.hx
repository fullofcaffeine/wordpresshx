package negative;

import wordpresshx.WordPress;

/** The generated PHP has a method for each ability. */
final class AbilityRunCollision {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/{id}", UserCan(Read), run_ability_find_todo, {
				ability: {
					name: "find-todo",
					label: "Find a todo",
					description: "Returns the todo with this id."
				}
			})
		]
	});

	public static function run_ability_find_todo(id:Int):NegativeTodo {
		return {id: id, title: "Todo"};
	}
}
