package negative;

import wordpresshx.WordPress;

/** Only the parameter named body takes the JSON body. */
final class RouteRecordNotBody {
	public static final definition = WordPress.plugin({
		routes: [Rest.post("/notes", UserCan(EditPosts), add)]
	});

	public static function add(note:NegativeNote):NegativeTodo {
		return {id: 1, title: note.text};
	}
}
