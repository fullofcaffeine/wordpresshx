package negative;

import wordpresshx.WordPress;

/**
	WordPress keeps POST /notes/{name} with GET /notes/{name}, the first route
	of that pattern, and checks both before POST /notes/latest.
**/
final class RouteShadowedByPattern {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/notes/{name}", Public, find),
			Rest.post("/notes/latest", UserCan(EditPosts), latest),
			Rest.post("/notes/{name}", UserCan(EditPosts), find)
		]
	});

	public static function find(name:String):NegativeTodo {
		return {id: name.length, title: name};
	}

	public static function latest():NegativeTodo {
		return {id: 1, title: "Latest"};
	}
}
