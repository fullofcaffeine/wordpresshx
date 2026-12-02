package negative;

import wordpresshx.WordPress;

final class RouteUnencodableReturn {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/scores/(?P<id>\\d+)",
				permission: Public,
				handler: score
			})
		]
	});

	public static function score(id:Int):Float {
		return id / 2;
	}
}
