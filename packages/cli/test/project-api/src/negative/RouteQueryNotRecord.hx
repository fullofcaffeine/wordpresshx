package negative;

import wordpresshx.WordPress;

/** The query values fill a record. */
final class RouteQueryNotRecord {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:String):NegativeTodo {
		return {id: 1, title: query};
	}
}
