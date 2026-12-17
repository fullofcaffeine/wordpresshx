package negative;

import wordpresshx.WordPress;

typedef Reading = {
	final sensor:String;
	final value:Float;
}

/** JSON numbers with a fraction have no exact Haxe type in a body. */
final class RouteBodyFloat {
	public static final definition = WordPress.plugin({
		routes: [Rest.post("/readings", UserCan(EditPosts), record)]
	});

	public static function record(body:Reading):NegativeTodo {
		return {id: 1, title: body.sensor};
	}
}
