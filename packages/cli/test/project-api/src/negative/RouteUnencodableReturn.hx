package negative;

import wordpresshx.WordPress;

final class RouteUnencodableReturn {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/scores/{id}", Public, score)]
	});

	public static function score(id:Int):Float {
		return id / 2;
	}
}
