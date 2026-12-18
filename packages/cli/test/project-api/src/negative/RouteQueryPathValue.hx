package negative;

import wordpresshx.WordPress;

/** The path value {query} takes the one name that receives the query string. */
final class RouteQueryPathValue {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes/{query}", Public, find)]
	});

	public static function find(query:String, filter:NegativeNote):NegativeTodo {
		return {id: 1, title: query + filter.text};
	}
}
