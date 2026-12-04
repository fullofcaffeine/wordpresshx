package negative;

import wordpresshx.WordPress;

typedef Node = {
	final name:String;
	final children:Array<Node>;
}

/** A recursive answer would expand without end; it is refused for now. */
final class RouteRecursiveType {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/tree", Public, tree)]
	});

	public static function tree():Node {
		return {name: "root", children: []};
	}
}
