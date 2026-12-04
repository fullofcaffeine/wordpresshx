package negative;

import wordpresshx.WordPress;

final class RouteOptionalField {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, show)]
	});

	public static function show(id:Int):{final id:Int; @:optional final note:String;} {
		return {id: id};
	}
}
