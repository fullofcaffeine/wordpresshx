package negative;

import wordpresshx.WordPress;

/** The path value {body} takes the one name that receives the JSON body. */
final class RouteBodyPathValue {
	public static final definition = WordPress.plugin({
		routes: [Rest.put("/notes/{body}", UserCan(EditPosts), save)]
	});

	public static function save(body:String, note:NegativeNote):NegativeTodo {
		return {id: 1, title: body + note.text};
	}
}
