package negative;

import wordpresshx.WordPress;

/** A body field takes no default, with or without the colon. */
final class RouteBodyDefaultNoColon {
	public static final definition = WordPress.plugin({
		routes: [Rest.post("/notes", UserCan(EditPosts), add)]
	});

	public static function add(body:Draft):NegativeTodo {
		return {id: 1, title: body.text};
	}
}

typedef Draft = {
	final text:String;
	@default(false) final pinned:Bool;
}
