package negative;

import wordpresshx.WordPress;

/** The adapter always passes the decoded body. */
final class RouteBodyOptionalParameter {
	public static final definition = WordPress.plugin({
		routes: [Rest.post("/notes", UserCan(EditPosts), add)]
	});

	public static function add(?body:NegativeNote):NegativeTodo {
		return {id: 1, title: "Note"};
	}
}
