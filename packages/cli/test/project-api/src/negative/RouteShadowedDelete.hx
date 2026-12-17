package negative;

import wordpresshx.WordPress;

/** WordPress calls the first DELETE route that matches, so /notes/latest after /notes/{name} never runs. */
final class RouteShadowedDelete {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/notes", Public, list),
			Rest.delete("/notes/{name}", UserCan(EditPosts), remove),
			Rest.delete("/notes/latest", UserCan(EditPosts), latest)
		]
	});

	public static function list():Array<NegativeTodo> {
		return [];
	}

	public static function remove(name:String):NegativeTodo {
		return {id: name.length, title: name};
	}

	public static function latest():NegativeTodo {
		return {id: 1, title: "Latest"};
	}
}
