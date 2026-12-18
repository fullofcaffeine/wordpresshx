package negative;

import wordpresshx.WordPress;

/** The query values come before the body. */
final class RouteQueryAfterBody {
	public static final definition = WordPress.plugin({
		routes: [Rest.post("/notes", UserCan(EditPosts), add)]
	});

	public static function add(body:NegativeNote, query:Options):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

typedef Options = {
	final ?dryRun:Bool;
}
