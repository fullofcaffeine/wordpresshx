package negative;

import wordpresshx.WordPress;

/** A JSON body is an object, which a record receives. */
final class RouteBodyNotRecord {
	public static final definition = WordPress.plugin({
		routes: [Rest.post("/notes", UserCan(EditPosts), add)]
	});

	public static function add(body:String):NegativeTodo {
		return {id: 1, title: body};
	}
}
