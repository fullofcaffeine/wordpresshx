package negative;

import wordpresshx.WordPress;

typedef Tagging = {
	final tags:Array<String>;
}

/** A request sends one JSON body, which body takes. */
final class RouteRecordBesideBody {
	public static final definition = WordPress.plugin({
		routes: [Rest.post("/notes", UserCan(EditPosts), add)]
	});

	public static function add(body:NegativeNote, tagging:Tagging):NegativeTodo {
		return {id: tagging.tags.length, title: body.text};
	}
}
