package negative;

import wordpresshx.WordPress;

final class RouteNestedNullable {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, show)]
	});

	public static function show(id:Int):{final id:Int; final note:Null<String>;} {
		return {id: id, note: null};
	}
}
