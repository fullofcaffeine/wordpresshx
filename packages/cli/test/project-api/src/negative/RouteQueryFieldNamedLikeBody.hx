package negative;

import wordpresshx.WordPress;

/** WordPress checks a body field against the query value's schema of its name. */
final class RouteQueryFieldNamedLikeBody {
	public static final definition = WordPress.plugin({
		routes: [Rest.post("/notes", UserCan(EditPosts), add)]
	});

	public static function add(query:Options, body:Draft):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

typedef Options = {
	final ?dryRun:Bool;
}

typedef Draft = {
	final text:String;
	final dryRun:Bool;
}
