package negative;

import wordpresshx.WordPress;

/** The path values come first, then the body. */
final class RouteBodyBeforePathValue {
	public static final definition = WordPress.plugin({
		routes: [Rest.put("/notes/{id}", UserCan(EditPosts), save)]
	});

	public static function save(body:NegativeNote, id:Int):NegativeTodo {
		return {id: id, title: body.text};
	}
}
