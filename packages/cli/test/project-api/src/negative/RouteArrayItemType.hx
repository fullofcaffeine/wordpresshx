package negative;

import wordpresshx.WordPress;

final class RouteArrayItemType {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/scores", Public, scores)]
	});

	public static function scores():Array<Float> {
		return [0.5];
	}
}
