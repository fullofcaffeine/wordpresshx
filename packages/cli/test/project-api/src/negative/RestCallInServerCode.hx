package negative;

import wordpresshx.WordPress;

final class RestCallInServerCode {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, NegativeTodos.show)]
	});

	public static function first():Void {
		Rest.call(NegativeTodos.show, {id: 1});
	}
}
