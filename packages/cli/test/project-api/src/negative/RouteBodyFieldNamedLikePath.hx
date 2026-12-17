package negative;

import wordpresshx.WordPress;

typedef Rename = {
	final id:String;
}

/** WordPress checks a body field named id against the schema of the path value {id}. */
final class RouteBodyFieldNamedLikePath {
	public static final definition = WordPress.plugin({
		routes: [Rest.put("/notes/{id}", UserCan(EditPosts), rename)]
	});

	public static function rename(id:Int, body:Rename):NegativeTodo {
		return {id: id, title: body.id};
	}
}
