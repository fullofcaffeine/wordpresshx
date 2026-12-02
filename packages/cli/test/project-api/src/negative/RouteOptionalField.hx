package negative;

import wordpresshx.WordPress;

final class RouteOptionalField {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<id>\\d+)",
				permission: Public,
				handler: show
			})
		]
	});

	public static function show(id:Int):{final id:Int; @:optional final note:String;} {
		return {id: id};
	}
}
