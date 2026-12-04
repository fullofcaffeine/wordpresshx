package negative;

import wordpresshx.WordPress;

final class RouteScalarReturn {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/names/{id}", Public, name)]
	});

	public static function name(id:Int):String {
		return "Todo " + id;
	}
}
