package negative;

import wordpresshx.WordPress;

/** POST /notes/{id} joins GET /notes/{id}, so WordPress calls it before POST /notes/{key}. */
final class RouteDuplicateJoined {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/notes/{id}", Public, NegativeTodos.show),
			Rest.post("/notes/{key}", UserCan(EditPosts), byKey),
			Rest.post("/notes/{id}", UserCan(EditPosts), NegativeTodos.show)
		]
	});

	public static function byKey(key:Int):NegativeTodo {
		return {id: key, title: "Key"};
	}
}
