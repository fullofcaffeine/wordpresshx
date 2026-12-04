package negative;

import wordpresshx.WordPress;

typedef Score = {
	final id:Int;
	final value:Float;
}

final class RouteUnencodableField {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/scores/{id}", Public, score)]
	});

	public static function score(id:Int):Score {
		return {id: id, value: id / 2};
	}
}
