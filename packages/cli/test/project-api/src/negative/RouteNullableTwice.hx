package negative;

import wordpresshx.WordPress;

typedef MaybeTodo = Null<NegativeTodo>;

final class RouteNullableTwice {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, show)]
	});

	public static function show(id:Int):Null<MaybeTodo> {
		return null;
	}
}
