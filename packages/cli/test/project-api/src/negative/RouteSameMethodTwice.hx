package negative;

import wordpresshx.WordPress;

/** Two POST routes on one path: WordPress calls only the first. */
final class RouteSameMethodTwice {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/notes", Public, list),
			Rest.post("/notes", UserCan(EditPosts), add),
			Rest.post("/notes", UserCan(EditOthersPosts), add)
		]
	});

	public static function list():Array<NegativeTodo> {
		return [];
	}

	public static function add(body:NegativeNote):NegativeTodo {
		return {id: 1, title: body.text};
	}
}
