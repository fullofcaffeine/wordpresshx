package negative;

import wordpresshx.WordPress;

typedef Move = {
	final to:{final ?shelf:String;};
}

/** Only a field of the body record itself may be optional. */
final class RouteBodyNestedOptional {
	public static final definition = WordPress.plugin({
		routes: [Rest.patch("/notes/{id}", UserCan(EditPosts), move)]
	});

	public static function move(id:Int, body:Move):NegativeTodo {
		return {id: id, title: "Moved"};
	}
}
