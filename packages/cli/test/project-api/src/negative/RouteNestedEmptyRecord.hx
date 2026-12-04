package negative;

import wordpresshx.WordPress;

final class RouteNestedEmptyRecord {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, show)]
	});

	public static function show(id:Int):{final id:Int; final meta:{};} {
		return {id: id, meta: {}};
	}
}
