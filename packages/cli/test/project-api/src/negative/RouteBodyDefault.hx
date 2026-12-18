package negative;

import wordpresshx.WordPress;

/** Only a query field takes a default; a body field left out is missing. */
final class RouteBodyDefault {
	public static final definition = WordPress.plugin({
		routes: [Rest.post("/notes", UserCan(EditPosts), add)]
	});

	public static function add(body:Draft):NegativeTodo {
		return {id: 1, title: body.text};
	}
}

typedef Draft = {
	final text:String;
	@:default(false) final pinned:Bool;
}
