package negative;

import wordpresshx.WordPress;

typedef Outline = {
	final title:String;
	final children:Array<Outline>;
}

/** A body type that contains itself has no finite JSON shape to check. */
final class RouteBodyRecursive {
	public static final definition = WordPress.plugin({
		routes: [Rest.post("/outlines", UserCan(EditPosts), add)]
	});

	public static function add(body:Outline):NegativeTodo {
		return {id: 1, title: body.title};
	}
}
