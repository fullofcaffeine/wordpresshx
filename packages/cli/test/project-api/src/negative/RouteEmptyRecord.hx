package negative;

import wordpresshx.WordPress;

final class RouteEmptyRecord {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, show)]
	});

	public static function show(id:Int):{} {
		return {};
	}
}
