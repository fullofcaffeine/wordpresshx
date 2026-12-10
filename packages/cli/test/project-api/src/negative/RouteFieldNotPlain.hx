package negative;

import wordpresshx.WordPress;

/** A method in a record would not be a value that WordPress can send. */
final class RouteFieldNotPlain {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, show)]
	});

	public static function show(id:Int):{final id:Int; function count():Int;} {
		return null;
	}
}
