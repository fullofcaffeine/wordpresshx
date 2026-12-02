package negative;

/** Helpers for REST negative fixtures; not fixtures themselves. */
final class NegativeTodos {
	public static function show(id:Int):NegativeTodo {
		return {id: id, title: "Todo"};
	}
}
